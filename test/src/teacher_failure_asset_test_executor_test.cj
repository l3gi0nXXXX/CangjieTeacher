package cangjie_teacher_test

import std.unittest.testmacro.*
import std.collection.*
import std.fs.*
import std.time.*
import stdx.encoding.json.*
import cangjie_teacher.*

class S2FailingFixtureExecutor <: TeacherAssetFixtureExecutor {
    private let identity = sealTeacherValidationIdentity("scaffold", "fake-scaffold-v1", "scaffold",
        "sha256:${teacherStableHash("s2-fake-runtime")}",
        "sha256:${teacherStableHash("s2-fake-control")}",
        "sha256:${teacherStableHash("s2-fake-prompt")}")
    public func executorKind(): String { "fake_contract" }
    public func providerIdentityHash(): String { "sha256:${teacherStableHash("fake")}" }
    public func modelVersion(): String { "fake-scaffold-v1" }
    public func validationIdentity(): TeacherValidationIdentity { identity }
    public func execute(target: TeacherAssetValidationTarget,
        fixture: TeacherAssetFixture): (Int64, String, String) {
        (1, "different", "synthetic failure transcript")
    }
}

public func s2Fixtures(): Array<TeacherAssetFixture> {
    [
        TeacherAssetFixture("positive-rune", "positive", "non_humaneval_experiment",
            "Render 中文🙂 at a Rune boundary.", "positive_passed"),
        TeacherAssetFixture("negative-byte", "negative", "non_humaneval_experiment",
            "Reject splitting one encoded Rune.", "negative_rejected"),
        TeacherAssetFixture("boundary-max", "boundary", "non_humaneval_experiment",
            "Accept the exact UTF-8 byte budget.", "boundary_passed"),
        TeacherAssetFixture("generalization-label", "generalization", "non_humaneval_experiment",
            "Apply the invariant to a generic label renderer.", "generalization_passed")
    ]
}

private class R6StudentVerifierRunner <: TeacherStudentRuntimeExecutor {
    public var calls: Int64 = 0
    public var request = ""
    public var candidateProjection = ""
    public var launchCommand = ""
    public var sandboxProfile = ""
    public var tamperFixture = false
    public var invalidEncoding = false
    public var malformed = false
    public var streamArray = false
    public var duplicateTerminal = false
    public var trailingAfterTerminal = false
    public var invalidNestedEvidence = false
    public var nestedEvidence = false
    public var structuredFallbackMode = ""
    public var streamPaddingSize: Int64 = 0
    public var thinkingTelemetryFrames: Int64 = 0
    public var trailingThinkingAfterTerminal = false
    public var textAssistantModel = "glm-5.2"
    public var exitCode: Int64 = 0
    public func execute(spec: TeacherStudentRuntimeSpec): TeacherStudentRuntimeResult {
        calls += 1
        request = teacherReadUtf8File("${spec.cwd}/prompt.final.md")
        candidateProjection = request
        launchCommand = spec.args[1]
        sandboxProfile = teacherReadUtf8File("${spec.cwd}/sandbox.sb")
        let structured = if (tamperFixture) {
            "{\"solution_cj\":\"positive_passed\",\"extra\":true}"
        } else if (invalidNestedEvidence) {
            "{\"solution_cj\":\"{\\\"actualEvidence\\\":\\\"positive_passed\\\",\\\"extra\\\":true}\"}"
        } else if (nestedEvidence) {
            "{\"solution_cj\":\"{\\\"actualEvidence\\\":\\\"positive_passed\\\"}\"}"
        } else { "{\"solution_cj\":\"positive_passed\"}" }
        let escapedStructured=structured.replace("\\","\\\\").replace("\"","\\\"")
        let textEvent="{\"type\":\"assistant\",\"message\":{\"role\":\"assistant\","+
            "\"model\":\"${textAssistantModel}\",\"content\":[{\"type\":\"text\",\"text\":\"${escapedStructured}\"}]}}"
        let envelope = "{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false," +
            "\"modelUsage\":{\"GLM-5.2\":{}},\"result\":\"${escapedStructured}\"}"
        let padding = String(Array<Rune>(streamPaddingSize, repeat: r'x'))
        let wrappedMode = structuredFallbackMode.startsWith("wrapped")
        let initEvent = "{\"type\":\"system\",\"subtype\":\"init\",\"model\":\"" +
            if (structuredFallbackMode == "wrong-model" ||
                structuredFallbackMode == "wrapped-wrong-model") { "other-model" } else { "GLM-5.2" } +
            "\",\"padding\":\"${padding}\"}"
        let input = if (structuredFallbackMode == "extra") {
            "{\"solution_cj\":\"positive_passed\",\"extra\":true}"
        } else if (wrappedMode && structuredFallbackMode != "wrapped-input") { "{}" }
        else { "{\"solution_cj\":\"positive_passed\"}" }
        let wrappedName = if (structuredFallbackMode == "wrapped-malformed") { "{malformed" }
        else if (structuredFallbackMode == "wrapped-wrong-name") {
            "{\\\"name\\\":\\\"Bash\\\",\\\"arguments\\\":{\\\"solution_cj\\\":\\\"positive_passed\\\"}}"
        } else if (structuredFallbackMode == "wrapped-extra-wrapper") {
            "{\\\"name\\\":\\\"StructuredOutput\\\",\\\"arguments\\\":{\\\"solution_cj\\\":\\\"positive_passed\\\"},\\\"extra\\\":true}"
        } else if (structuredFallbackMode == "wrapped-extra-arguments") {
            "{\\\"name\\\":\\\"StructuredOutput\\\",\\\"arguments\\\":{\\\"solution_cj\\\":\\\"positive_passed\\\",\\\"extra\\\":true}}"
        } else if (structuredFallbackMode == "wrapped-empty") {
            "{\\\"name\\\":\\\"StructuredOutput\\\",\\\"arguments\\\":{\\\"solution_cj\\\":\\\"\\\"}}"
        } else {
            "{\\\"name\\\":\\\"StructuredOutput\\\",\\\"arguments\\\":{\\\"solution_cj\\\":\\\"positive_passed\\\"}}"
        }
        let toolName = if (wrappedMode) { wrappedName }
            else if (structuredFallbackMode == "tool") { "Bash" } else { "StructuredOutput" }
        let assistantModel = if (structuredFallbackMode == "wrapped-wrong-model") {
            "other-model"
        } else { "glm-5.2" }
        let extraTool = if (structuredFallbackMode == "wrapped-multiple") {
            ",{\"type\":\"tool_use\",\"name\":\"Bash\",\"id\":\"native-2\",\"input\":{}}"
        } else { "" }
        let tool = "{\"type\":\"assistant\",\"message\":{\"role\":\"assistant\"," +
            "\"model\":\"${assistantModel}\",\"content\":[{\"type\":\"tool_use\",\"name\":\"${toolName}\"," +
            "\"id\":\"native-1\",\"input\":${input}}${extraTool}]}}"
        let ack = "{\"type\":\"user\",\"message\":{\"role\":\"user\",\"content\":[{" +
            "\"type\":\"tool_result\",\"tool_use_id\":\"native-1\",\"content\":\"" +
            if (structuredFallbackMode == "wrong-subtype") { "forged" } else {
                "Structured output provided successfully" } + "\"}]}}"
        let fallback = if (structuredFallbackMode == "duplicate") {
            "[${initEvent},${tool},${tool},${ack}]"
        } else { "[${initEvent},${tool},${ack}]" }
        let wrappedTerminal = "{\"type\":\"result\",\"subtype\":\"error_max_turns\",\"is_error\":true}"
        var telemetry = ""
        for (_ in 0..thinkingTelemetryFrames) {
            telemetry += "{\"type\":\"system\",\"subtype\":\"thinking_tokens\",\"token_count\":1}\n"
        }
        let trailingTelemetry = if (trailingThinkingAfterTerminal) {
            "\n{\"type\":\"system\",\"subtype\":\"thinking_tokens\",\"token_count\":1}"
        } else { "" }
        let output = if (wrappedMode) { "[${initEvent},${tool},${wrappedTerminal}]" }
            else if (!structuredFallbackMode.isEmpty()) { fallback }
            else if (malformed) { "{malformed" }
            else if (duplicateTerminal) { "[${initEvent},${textEvent},${envelope},${envelope}]" }
            else if (trailingAfterTerminal) { "[${initEvent},${textEvent},${envelope},${initEvent}]" }
            else if (thinkingTelemetryFrames > 0) {
                initEvent+"\n"+telemetry+textEvent+"\n"+envelope+trailingTelemetry
            }
            else if (streamArray) { "[${initEvent},${textEvent},${envelope}]" }
            else { initEvent+"\n"+textEvent+"\n"+envelope }
        if (invalidEncoding) {
            File.writeTo(Path("${spec.cwd}/transcript.json"), [UInt8(0xff)])
        }
        TeacherStudentRuntimeResult(exitCode,
            if (invalidEncoding) { "" } else { output },
            "provider stderr must stay separate")
    }
}

private func r6Control(model: String, retryBudget!: Int64 = 0): String {
    renderTeacherStudentCompletionControl(TeacherStudentCompletionControl(
        "D-ckb-mcp-http", "completion-only-v1", 1,
        "sha256:${teacherStableHash(teacherStudentCompletionOutputSchema())}",
        "sha256:${teacherStableHash("sampling")}", 65536, retryBudget, 600,
        "sha256:${teacherStableHash("runtime-config")}",
        teacherStudentCompletionCommandHash(model)))
}

private class TtrSequencedRunner <: TeacherStudentRuntimeExecutor {
    public let modes: Array<String>
    public var calls: Int64 = 0
    public let roots = ArrayList<String>()
    public init(modes: Array<String>) { this.modes = modes }
    public func execute(spec: TeacherStudentRuntimeSpec): TeacherStudentRuntimeResult {
        roots.add(spec.cwd)
        let mode = modes[calls]
        calls += 1
        if (mode == "timeout") { return TeacherStudentRuntimeResult(124, "", "", timedOut: true) }
        if (mode == "process") { return TeacherStudentRuntimeResult(127, "", "") }
        if (mode == "empty") { return TeacherStudentRuntimeResult(0, "", "") }
        if (mode == "malformed") { return TeacherStudentRuntimeResult(0, "{malformed", "") }
        if (mode == "invalid-encoding") {
            File.writeTo(Path("${spec.cwd}/transcript.json"), [UInt8(0xff)])
            return TeacherStudentRuntimeResult(0, "", "")
        }
        let initEvent = "{\"type\":\"system\",\"subtype\":\"init\",\"model\":\"GLM-5.2\"}"
        if (mode == "no-terminal") { return TeacherStudentRuntimeResult(0, initEvent, "") }
        if (mode == "api") {
            return TeacherStudentRuntimeResult(1, initEvent + "\n" +
                "{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":true," +
                "\"terminal_reason\":\"api_error\"}", "")
        }
        let observedModel = if (mode == "identity") { "other-model" } else { "glm-5.2" }
        let solution = if (mode == "business" || mode == "schema") {
            "{\\\"solution_cj\\\":\\\"positive_passed\\\",\\\"extra\\\":true}"
        } else { "{\\\"solution_cj\\\":\\\"positive_passed\\\"}" }
        let assistant = "{\"type\":\"assistant\",\"message\":{" +
            "\"role\":\"assistant\",\"model\":\"${observedModel}\"," +
            "\"content\":[{\"type\":\"text\",\"text\":\"${solution}\"}]}}"
        let terminal = "{\"type\":\"result\",\"subtype\":\"success\"," +
            "\"is_error\":false,\"modelUsage\":{\"GLM-5.2\":{}}," +
            "\"result\":\"${solution}\"}"
        TeacherStudentRuntimeResult(0, initEvent + "\n" + assistant + "\n" + terminal, "")
    }
}

private func ttrRejectedCompletionResult(mode: String): (String, Int64) {
    let root = "/tmp/teacher-ttr-neg-${mode}-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
    try {
        Directory.create(Path("${root}/workspace"), recursive: true)
        _ = teacherAtomicWrite("${root}/runtime", "runtime\n")
        let canonical = canonicalize(Path(root)).toString()
        let control = r6Control("GLM-5.2", retryBudget: 3)
        _ = teacherAtomicWrite("${root}/completion-control.json", control)
        let identity = r6Identity("${canonical}/runtime", control)
        let runner = TtrSequencedRunner([mode, "success", "success", "success"])
        let executor = StudentCompletionNonHumanEvalExecutor("${canonical}/runtime", canonical,
            "${canonical}/workspace", "${canonical}/completion-control.json", identity,
            executor: runner)
        var diagnostic = ""
        try { _ = executeTeacherAssetFixtureBundle([s2Fixtures()[0]], executor,
            buildTeacherAssetValidationTarget("rules", "candidate", "none", identity)) }
        catch (e: Exception) { diagnostic = e.message }
        (diagnostic, runner.calls)
    } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
}

private func r6Identity(runtimeExecutable: String, control: String): TeacherValidationIdentity {
    sealTeacherValidationIdentity("codex", "GLM-5.2", "claude-code-2.1.0",
        teacherValidationExecutableHash(runtimeExecutable),
        "sha256:${teacherStableHash(control)}",
        "sha256:${teacherStableHash("prompt-capability-v1")}")
}

private class R6CandidateDriftExecutor <: TeacherAssetFixtureExecutor {
    private let identity: TeacherValidationIdentity
    public init(identity: TeacherValidationIdentity) { this.identity = identity }
    public func executorKind(): String { "student_completion_non_humaneval" }
    public func providerIdentityHash(): String { identity.identityHash }
    public func modelVersion(): String { identity.modelVersion }
    public func validationIdentity(): TeacherValidationIdentity { identity }
    public func execute(target: TeacherAssetValidationTarget,
        fixture: TeacherAssetFixture): (Int64, String, String) {
        let drifted = buildTeacherAssetValidationTarget(target.lane,
            target.candidateVisibleProjection + " drift", target.baseCompositeHash, identity)
        let transcript = buildTeacherStudentValidationTranscript(fixture, drifted,
            fixture.expectedEvidence, "sha256:${teacherStableHash("verified")}", 0)
        (0, fixture.expectedEvidence, renderTeacherStudentValidationTranscript(transcript))
    }
}

@Test
public class TeacherFailureAssetTestExecutorTest {
    // R6-T1-UT: canonical identity bytes and transcript hashes are deterministic.
    @TestCase public func r6T1IdentityAndTranscriptContract(): Unit {
        // Frozen against CKB ckbStudentCompletionCommandHash("GLM-5.2").
        @Expect(teacherStudentCompletionCommandHash("GLM-5.2"),
            "sha256:74dbc82f34b1844efa9819d56b4707ead4cf93e37a34d5841fff79dee828cf1a")
        let guardedCommand = teacherStudentCompletionCommand("/CKB/GROUP", "/CKB/HOME",
            "/CKB/PROFILE", "/CKB/RUNTIME", "GLM-5.2", "/CKB/TRANSCRIPT", "/CKB/STDERR")
        @Expect(guardedCommand.contains("CLAUDE_CODE_DISABLE_NONSTREAMING_FALLBACK=1"), true)
        @Expect("sha256:${teacherStableHash(guardedCommand.replace(" CLAUDE_CODE_DISABLE_NONSTREAMING_FALLBACK=1", ""))}",
            "sha256:bdc79eb008b91b805475cf28cda90445f879dbf00d28e61cbfa040ef674a8a93")
        @Expect(teacherStudentCompletionCommand("/CKB/GROUP", "/CKB/HOME", "/CKB/PROFILE",
            "/CKB/RUNTIME", "GLM-5.2", "/CKB/TRANSCRIPT", "/CKB/STDERR")
            .contains("CLAUDE_CODE_DISABLE_THINKING=1"), true)
        @Expect(teacherStudentCompletionCommand("/CKB/GROUP", "/CKB/HOME", "/CKB/PROFILE",
            "/CKB/RUNTIME", "GLM-5.2", "/CKB/TRANSCRIPT", "/CKB/STDERR")
            .contains("CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING=1"), true)
        @Expect(teacherStudentCompletionCommand("/CKB/GROUP", "/CKB/HOME", "/CKB/PROFILE",
            "/CKB/RUNTIME", "GLM-5.2", "/CKB/TRANSCRIPT", "/CKB/STDERR")
            .contains("DISABLE_INTERLEAVED_THINKING=1"), true)
        @Expect(teacherStudentCompletionCommand("/CKB/GROUP", "/CKB/HOME", "/CKB/PROFILE",
            "/CKB/RUNTIME", "GLM-5.2", "/CKB/TRANSCRIPT", "/CKB/STDERR")
            .contains("CLAUDE_CODE_EFFORT_LEVEL=low"), true)
        @Expect(teacherStudentCompletionCommand("/CKB/GROUP", "/CKB/HOME", "/CKB/PROFILE",
            "/CKB/RUNTIME", "GLM-5.2", "/CKB/TRANSCRIPT", "/CKB/STDERR")
            .contains("MAX_THINKING_TOKENS=1024"), true)
        @Expect(teacherStudentCompletionCommand("/CKB/GROUP", "/CKB/HOME", "/CKB/PROFILE",
            "/CKB/RUNTIME", "GLM-5.2", "/CKB/TRANSCRIPT", "/CKB/STDERR")
            .contains("CLAUDE_CODE_MAX_OUTPUT_TOKENS=65536"), true)
        @Expect(teacherStudentCompletionCommand("/CKB/GROUP", "/CKB/HOME", "/CKB/PROFILE",
            "/CKB/RUNTIME", "GLM-5.2", "/CKB/TRANSCRIPT", "/CKB/STDERR")
            .contains("--max-turns 1"), true)
        @Expect(teacherStudentCompletionCommand("/CKB/GROUP", "/CKB/HOME", "/CKB/PROFILE",
            "/CKB/RUNTIME", "GLM-5.2", "/CKB/TRANSCRIPT", "/CKB/STDERR")
            .contains("--json-schema"), false)
        @Expect(teacherStudentCompletionCommand("/CKB/GROUP", "/CKB/HOME", "/CKB/PROFILE",
            "/CKB/RUNTIME", "GLM-5.2", "/CKB/TRANSCRIPT", "/CKB/STDERR")
            .contains("CLAUDE_CODE_EXTRA_BODY='{\"metadata\":{},\"thinking\":{\"type\":\"disabled\"}}'"), true)
        let identity = sealTeacherValidationIdentity("codex", "gpt-5.6-sol", "claude-code-2.1.0",
            "sha256:${teacherStableHash("runtime")}", "sha256:${teacherStableHash("control")}",
            "sha256:${teacherStableHash("prompt")}")
        let raw = renderTeacherValidationIdentity(identity)
        @Expect(raw.endsWith("\n"), true)
        @Expect(parseTeacherValidationIdentity(raw).identityHash, identity.identityHash)
        let fixture = s2Fixtures()[0]
        let target = buildTeacherAssetValidationTarget("rules", "# Student Rules\n\n中文🙂\n",
            "none", identity)
        let transcript = buildTeacherStudentValidationTranscript(fixture, target,
            fixture.expectedEvidence, "sha256:${teacherStableHash("verified")}", 0)
        @Expect(parseTeacherStudentValidationTranscript(
            renderTeacherStudentValidationTranscript(transcript)).candidateVisibleHash,
            target.candidateProjectionHash)
    }

    // TTR-UT-01 / TTR-BND-01: canonical control accepts only retry budgets 0..10.
    @TestCase public func ttrUt01CompletionControlRetryBudgetContract(): Unit {
        let raw = r6Control("GLM-5.2")
        @Expect(parseTeacherStudentCompletionControl(raw).transportRetryBudget, Int64(0))
        @Expect(renderTeacherStudentCompletionControl(
            parseTeacherStudentCompletionControl(raw)), raw)
        for (budget in [Int64(-1), Int64(11)]) {
            var diagnostic = ""
            try { _ = r6Control("GLM-5.2", retryBudget: budget) }
            catch (e: Exception) { diagnostic = e.message }
            @Expect(diagnostic, "student_completion_control_invalid")
        }
    }

    // TTR-POS-01: timeout/process/API/no-terminal failures retry in isolated roots.
    @TestCase public func ttrPos01RetriesOnlyTransientTransportFailures(): Unit {
        let root = "/tmp/teacher-ttr-pos-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path("${root}/workspace"), recursive: true)
            _ = teacherAtomicWrite("${root}/runtime", "runtime 中文🙂\n")
            let canonical = canonicalize(Path(root)).toString()
            let control = r6Control("GLM-5.2", retryBudget: 4)
            _ = teacherAtomicWrite("${root}/completion-control.json", control)
            let identity = r6Identity("${canonical}/runtime", control)
            let runner = TtrSequencedRunner(
                ["timeout", "process", "api", "no-terminal", "success"])
            let executor = StudentCompletionNonHumanEvalExecutor("${canonical}/runtime", canonical,
                "${canonical}/workspace", "${canonical}/completion-control.json", identity,
                executor: runner)
            let target = buildTeacherAssetValidationTarget("rules", "候选🙂", "none", identity)
            let result = executeTeacherAssetFixtureBundle([s2Fixtures()[0]], executor, target)[0]
            @Expect(result.passed, true)
            @Expect(result.actualEvidence, "positive_passed")
            @Expect(runner.calls, Int64(5))
            for (index in 0..runner.roots.size) {
                @Expect(runner.roots[index].endsWith("attempt-${index + 1}"), true)
                @Expect(exists(Path(runner.roots[index]).join("prompt.final.md")), true)
            }
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }

    // TTR-POS-02: exit-zero empty or malformed streams have no frozen completion and retry.
    @TestCase public func ttrPos02RetriesExitZeroIncompleteStreams(): Unit {
        for (mode in ["empty", "malformed"]) {
            let root = "/tmp/teacher-ttr-pos-${mode}-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
            try {
                Directory.create(Path("${root}/workspace"), recursive: true)
                _ = teacherAtomicWrite("${root}/runtime", "runtime\n")
                let canonical = canonicalize(Path(root)).toString()
                let control = r6Control("GLM-5.2", retryBudget: 1)
                _ = teacherAtomicWrite("${root}/completion-control.json", control)
                let identity = r6Identity("${canonical}/runtime", control)
                let runner = TtrSequencedRunner([mode, "success"])
                let executor = StudentCompletionNonHumanEvalExecutor("${canonical}/runtime",
                    canonical, "${canonical}/workspace", "${canonical}/completion-control.json",
                    identity, executor: runner)
                let target = buildTeacherAssetValidationTarget("rules", "中文🙂", "none", identity)
                @Expect(executeTeacherAssetFixtureBundle([s2Fixtures()[0]], executor,
                    target)[0].passed, true)
                @Expect(runner.calls, Int64(2))
            } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
        }
    }

    // TTR-BND-01: invalid UTF-8 is retryable and cannot contaminate the next attempt.
    @TestCase public func ttrBnd01RetriesInvalidUtf8InIsolatedAttempt(): Unit {
        let root = "/tmp/teacher-ttr-bnd-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path("${root}/workspace"), recursive: true)
            _ = teacherAtomicWrite("${root}/runtime", "runtime\n")
            let canonical = canonicalize(Path(root)).toString()
            let control = r6Control("GLM-5.2", retryBudget: 1)
            @Expect(parseTeacherStudentCompletionControl(
                r6Control("GLM-5.2", retryBudget: 10)).transportRetryBudget, Int64(10))
            _ = teacherAtomicWrite("${root}/completion-control.json", control)
            let identity = r6Identity("${canonical}/runtime", control)
            let runner = TtrSequencedRunner(["invalid-encoding", "success"])
            let executor = StudentCompletionNonHumanEvalExecutor("${canonical}/runtime", canonical,
                "${canonical}/workspace", "${canonical}/completion-control.json", identity,
                executor: runner)
            let target = buildTeacherAssetValidationTarget("rules", "中文🙂", "none", identity)
            @Expect(executeTeacherAssetFixtureBundle([s2Fixtures()[0]], executor, target)[0].passed,
                true)
            @Expect(runner.calls, Int64(2))
            @Expect(exists(Path(runner.roots[0]).join("transcript.json")), true)
            @Expect(runner.roots[0] != runner.roots[1], true)

            Directory.create(Path("${root}/workspace-exhausted"), recursive: true)
            let exhaustedRunner = TtrSequencedRunner(["invalid-encoding", "invalid-encoding"])
            let exhaustedExecutor = StudentCompletionNonHumanEvalExecutor(
                "${canonical}/runtime", canonical, "${canonical}/workspace-exhausted",
                "${canonical}/completion-control.json", identity, executor: exhaustedRunner)
            var exhaustedDiagnostic = ""
            try { _ = executeTeacherAssetFixtureBundle([s2Fixtures()[0]], exhaustedExecutor,
                buildTeacherAssetValidationTarget("rules", "耗尽🙂", "none", identity)) }
            catch (e: Exception) { exhaustedDiagnostic = e.message }
            @Expect(exhaustedDiagnostic, "invalid_response_encoding")
            @Expect(exhaustedRunner.calls, Int64(2))
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }

    // TTR-NEG-01: a complete identity failure never retries.
    @TestCase public func ttrNeg01DoesNotRetryIdentityFailure(): Unit {
        let result = ttrRejectedCompletionResult("identity")
        @Expect(result[0], "student_validation_identity_mismatch")
        @Expect(result[1], Int64(1))
    }

    // TTR-NEG-02: a complete verifier/business failure never retries.
    @TestCase public func ttrNeg02DoesNotRetryBusinessFailure(): Unit {
        let result = ttrRejectedCompletionResult("business")
        @Expect(result[0], "candidate_test_evidence_invalid")
        @Expect(result[1], Int64(1))
    }

    // TTR-NEG-03: a parseable terminal schema failure is frozen and never retried.
    @TestCase public func ttrNeg03DoesNotRetryCompleteTerminalSchemaFailure(): Unit {
        let result = ttrRejectedCompletionResult("schema")
        @Expect(result[0], "candidate_test_evidence_invalid")
        @Expect(result[1], Int64(1))
    }

    // TTR-HIST-01: budget zero preserves the historical single-attempt contract.
    @TestCase public func ttrHist01ZeroBudgetRemainsSingleAttempt(): Unit {
        let root = "/tmp/teacher-ttr-hist-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path("${root}/workspace"), recursive: true)
            _ = teacherAtomicWrite("${root}/runtime", "runtime\n")
            let canonical = canonicalize(Path(root)).toString()
            let control = r6Control("GLM-5.2")
            _ = teacherAtomicWrite("${root}/completion-control.json", control)
            let identity = r6Identity("${canonical}/runtime", control)
            let runner = TtrSequencedRunner(["success"])
            let executor = StudentCompletionNonHumanEvalExecutor("${canonical}/runtime", canonical,
                "${canonical}/workspace", "${canonical}/completion-control.json", identity,
                executor: runner)
            @Expect(executeTeacherAssetFixtureBundle([s2Fixtures()[0]], executor,
                buildTeacherAssetValidationTarget("rules", "candidate", "none", identity))[0].passed,
                true)
            @Expect(runner.calls, Int64(1))
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }

    // R6-T1-POS/BND: production runner receives the exact Unicode candidate projection.
    @TestCase public func r6T1StudentExecutorIsCandidateAware(): Unit {
        let root = "/tmp/teacher-r6-t1-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path("${root}/workspace"), recursive: true)
            _ = teacherAtomicWrite("${root}/runtime", "deterministic provider runtime\n")
            let canonical = canonicalize(Path(root)).toString()
            let runtime = "${canonical}/runtime"
            let control = r6Control("GLM-5.2")
            _ = teacherAtomicWrite("${root}/completion-control.json", control)
            let runner = R6StudentVerifierRunner(); runner.streamArray = true
            runner.streamPaddingSize = 40000
            let identity = r6Identity(runtime, control)
            let executor = StudentCompletionNonHumanEvalExecutor(runtime, canonical, "${canonical}/workspace",
                "${canonical}/completion-control.json", identity, executor: runner)
            let projection = "# Student Rules\n\nKeep 中文🙂 on Rune boundaries.\n"
            let target = buildTeacherAssetValidationTarget("rules", projection, "none", identity)
            let results = executeTeacherAssetFixtureBundle([s2Fixtures()[0]], executor, target)
            @Expect(results[0].passed, true); @Expect(runner.calls, 1)
            @Expect(runner.candidateProjection.contains(projection.replace("\n", "\\n")), true)
            @Expect(runner.request.contains("positive_passed"), false)
            @Expect(runner.request.contains("expectedEvidence"), false)
            @Expect(runner.request.contains(
                "Return exactly one JSON object with only the string field solution_cj"), true)
            @Expect(runner.request.contains("Emit compact raw JSON only"), true)
            @Expect(runner.request.contains("do not use Markdown, code fences"), true)
            @Expect(runner.request.contains("Set solution_cj to only the exact evidence token"), true)
            @Expect(runner.request.contains("actualEvidence"), false)
            @Expect(runner.request.contains("only the exact evidence token requested by input"), true)
            @Expect(runner.request.contains("do not add explanations, punctuation, prefixes, or suffixes"), true)
            @Expect(runner.launchCommand.contains("--tools ''"), true)
            @Expect(runner.launchCommand.contains("--setting-sources ''"), true)
            @Expect(runner.launchCommand.contains("< '${canonical}/workspace/"), true)
            @Expect(runner.sandboxProfile.contains("(deny default)"), true)
            @Expect(runner.sandboxProfile.contains("(allow default)"), false)
            @Expect(runner.sandboxProfile.contains("/Users/"), false)
            @Expect(runner.sandboxProfile.contains(".claude"), false)
            @Expect(parseTeacherStudentValidationTranscript(results[0].transcript)
                .validationIdentityHash, identity.identityHash)

            Directory.create(Path("${root}/workspace-qualified-model"), recursive: true)
            let qualifiedRunner = R6StudentVerifierRunner()
            qualifiedRunner.textAssistantModel = "openai/glm-5.2"
            let qualifiedExecutor = StudentCompletionNonHumanEvalExecutor(runtime, canonical,
                "${canonical}/workspace-qualified-model", "${canonical}/completion-control.json",
                identity, executor: qualifiedRunner)
            @Expect(executeTeacherAssetFixtureBundle([s2Fixtures()[0]], qualifiedExecutor,
                target)[0].passed, true)

            Directory.create(Path("${root}/workspace-canonical-model"), recursive: true)
            let canonicalRunner = R6StudentVerifierRunner()
            canonicalRunner.textAssistantModel = "GLM-5.2"
            let canonicalExecutor = StudentCompletionNonHumanEvalExecutor(runtime, canonical,
                "${canonical}/workspace-canonical-model", "${canonical}/completion-control.json",
                identity, executor: canonicalRunner)
            @Expect(executeTeacherAssetFixtureBundle([s2Fixtures()[0]], canonicalExecutor,
                target)[0].passed, true)

            var expandedProjection = "# Student Rules\n\n中文🙂\n"
            while (expandedProjection.toArray().size <= 32768) { expandedProjection += "a" }
            let expandedTarget = buildTeacherAssetValidationTarget("rules", expandedProjection,
                "none", identity)
            Directory.create(Path("${root}/workspace-expanded"), recursive: true)
            let expandedRunner = R6StudentVerifierRunner()
            let expandedExecutor = StudentCompletionNonHumanEvalExecutor(runtime, canonical,
                "${canonical}/workspace-expanded", "${canonical}/completion-control.json",
                identity, executor: expandedRunner)
            @Expect(executeTeacherAssetFixtureBundle([s2Fixtures()[0]], expandedExecutor,
                expandedTarget)[0].passed, true)
            @Expect(expandedRunner.candidateProjection.contains("中文🙂"), true)

            var oversizedProjection = ""
            while (oversizedProjection.toArray().size <= 65536) { oversizedProjection += "a" }
            var oversizedDiagnostic = ""
            try { _ = buildTeacherAssetValidationTarget("rules", oversizedProjection, "none", identity) }
            catch (e: Exception) { oversizedDiagnostic = e.message }
            @Expect(oversizedDiagnostic, "candidate_test_evidence_invalid")

            Directory.create(Path("${root}/workspace-nested"), recursive: true)
            let nestedRunner = R6StudentVerifierRunner(); nestedRunner.nestedEvidence = true
            let nestedExecutor = StudentCompletionNonHumanEvalExecutor(runtime, canonical,
                "${canonical}/workspace-nested", "${canonical}/completion-control.json",
                identity, executor: nestedRunner)
            @Expect(executeTeacherAssetFixtureBundle([s2Fixtures()[0]], nestedExecutor, target)[0].passed, true)

            Directory.create(Path("${root}/workspace-structured-fallback"), recursive: true)
            let fallbackRunner = R6StudentVerifierRunner(); fallbackRunner.structuredFallbackMode = "valid"
            fallbackRunner.exitCode = 1
            let fallbackExecutor = StudentCompletionNonHumanEvalExecutor(runtime, canonical,
                "${canonical}/workspace-structured-fallback", "${canonical}/completion-control.json",
                identity, executor: fallbackRunner)
            let fallbackResult = executeTeacherAssetFixtureBundle([s2Fixtures()[0]],
                fallbackExecutor, target)[0]
            @Expect(fallbackResult.passed, true)
            @Expect(fallbackResult.exitCode, Int64(0))

            Directory.create(Path("${root}/workspace-wrapped-name-fallback"), recursive: true)
            let wrappedRunner = R6StudentVerifierRunner()
            wrappedRunner.structuredFallbackMode = "wrapped"; wrappedRunner.exitCode = 9
            let wrappedExecutor = StudentCompletionNonHumanEvalExecutor(runtime, canonical,
                "${canonical}/workspace-wrapped-name-fallback", "${canonical}/completion-control.json",
                identity, executor: wrappedRunner)
            let wrappedResult = executeTeacherAssetFixtureBundle([s2Fixtures()[0]],
                wrappedExecutor, target)[0]
            @Expect(wrappedResult.passed, true)
            @Expect(wrappedResult.actualEvidence, "positive_passed")
            @Expect(wrappedResult.exitCode, Int64(0))
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }

    // R6-T1-NEG: runner response tamper and executable identity drift fail closed.
    @TestCase public func r6T1StudentExecutorRejectsTamper(): Unit {
        let root = "/tmp/teacher-r6-t1-neg-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path("${root}/workspace"), recursive: true)
            _ = teacherAtomicWrite("${root}/runtime", "runtime-a\n")
            let canonical = canonicalize(Path(root)).toString()
            let runtime = "${canonical}/runtime"
            let control = r6Control("GLM-5.2")
            _ = teacherAtomicWrite("${root}/completion-control.json", control)
            let identity = r6Identity(runtime, control); let runner = R6StudentVerifierRunner()
            runner.tamperFixture = true
            let executor = StudentCompletionNonHumanEvalExecutor(runtime, canonical, "${canonical}/workspace",
                "${canonical}/completion-control.json", identity, executor: runner)
            let target = buildTeacherAssetValidationTarget("rules", "candidate", "none", identity)
            var diagnostic = ""
            try { _ = executeTeacherAssetFixtureBundle([s2Fixtures()[0]], executor, target) }
            catch (e: Exception) { diagnostic = e.message }
            @Expect(diagnostic, "candidate_test_evidence_invalid")
            _ = teacherAtomicWrite("${root}/other-runtime", "runtime-b\n")
            var drift = ""
            try { _ = StudentCompletionNonHumanEvalExecutor("${canonical}/other-runtime", canonical,
                "${canonical}/workspace",
                "${canonical}/completion-control.json", identity, executor: runner) }
            catch (e: Exception) { drift = e.message }
            @Expect(drift, "student_validation_identity_mismatch")

            var escaped = ""
            try { _ = StudentCompletionNonHumanEvalExecutor(runtime, canonical, "${canonical}/../",
                "${canonical}/completion-control.json", identity, executor: runner) }
            catch (e: Exception) { escaped = e.message }
            @Expect(escaped, "artifact_input_invalid")

            Directory.create(Path("${root}/workspace-invalid-utf8"), recursive: true)
            let invalidRunner = R6StudentVerifierRunner(); invalidRunner.invalidEncoding = true
            let invalidExecutor = StudentCompletionNonHumanEvalExecutor(runtime, canonical,
                "${canonical}/workspace-invalid-utf8", "${canonical}/completion-control.json",
                identity, executor: invalidRunner)
            var encoding = ""
            try { _ = executeTeacherAssetFixtureBundle([s2Fixtures()[0]], invalidExecutor,
                buildTeacherAssetValidationTarget("rules", "different-candidate", "none", identity)) }
            catch (e: Exception) { encoding = e.message }
            @Expect(encoding, "invalid_response_encoding")

            var candidateDrift = ""
            try { _ = executeTeacherAssetFixtureBundle([s2Fixtures()[0]],
                R6CandidateDriftExecutor(identity),
                buildTeacherAssetValidationTarget("rules", "bound-candidate", "none", identity)) }
            catch (e: Exception) { candidateDrift = e.message }
            @Expect(candidateDrift, "candidate_test_evidence_invalid")

            Directory.create(Path("${root}/workspace-control-drift"), recursive: true)
            let controlRunner = R6StudentVerifierRunner()
            let controlExecutor = StudentCompletionNonHumanEvalExecutor(runtime, canonical,
                "${canonical}/workspace-control-drift", "${canonical}/completion-control.json",
                identity, executor: controlRunner)
            _ = teacherAtomicWrite("${root}/completion-control.json",
                control.replace("\"transportRetryBudget\":0", "\"transportRetryBudget\":1"))
            var controlDrift = ""
            try { _ = executeTeacherAssetFixtureBundle([s2Fixtures()[0]], controlExecutor,
                buildTeacherAssetValidationTarget("rules", "control-bound", "none", identity)) }
            catch (e: Exception) { controlDrift = e.message }
            @Expect(controlDrift, "student_validation_identity_mismatch")
            @Expect(controlRunner.calls, Int64(0))

            _ = teacherAtomicWrite("${root}/completion-control.json", control)
            for ((name, model) in [("wrong-provider", "other/glm-5.2"),
                ("wrong-model", "openai/glm-5.1"), ("suffix", "openai/glm-5.2-extra"),
                ("case", "OpenAI/GLM-5.2"), ("empty", "")]) {
                Directory.create(Path("${root}/workspace-${name}"), recursive: true)
                let rejectedRunner = R6StudentVerifierRunner()
                rejectedRunner.textAssistantModel = model
                let rejectedExecutor = StudentCompletionNonHumanEvalExecutor(runtime, canonical,
                    "${canonical}/workspace-${name}", "${canonical}/completion-control.json",
                    identity, executor: rejectedRunner)
                var rejected = ""
                try { _ = executeTeacherAssetFixtureBundle([s2Fixtures()[0]], rejectedExecutor,
                    buildTeacherAssetValidationTarget("rules", "${name}-bound", "none", identity)) }
                catch (e: Exception) { rejected = e.message }
                @Expect(rejected, "student_validation_identity_mismatch")
            }

            Directory.create(Path("${root}/workspace-nonzero"), recursive: true)
            let nonzeroRunner = R6StudentVerifierRunner(); nonzeroRunner.exitCode = 9
            // Restore the frozen control before exercising the process-exit boundary.
            _ = teacherAtomicWrite("${root}/completion-control.json", control)
            let nonzeroExecutor = StudentCompletionNonHumanEvalExecutor(runtime, canonical,
                "${canonical}/workspace-nonzero", "${canonical}/completion-control.json",
                identity, executor: nonzeroRunner)
            let nonzeroResult = executeTeacherAssetFixtureBundle([s2Fixtures()[0]], nonzeroExecutor,
                buildTeacherAssetValidationTarget("rules", "nonzero-bound", "none", identity))[0]
            @Expect(nonzeroResult.passed, true)
            @Expect(nonzeroResult.actualEvidence, "positive_passed")
            @Expect(nonzeroResult.exitCode, Int64(0))

            Directory.create(Path("${root}/workspace-malformed"), recursive: true)
            let malformedRunner = R6StudentVerifierRunner(); malformedRunner.malformed = true
            let malformedExecutor = StudentCompletionNonHumanEvalExecutor(runtime, canonical,
                "${canonical}/workspace-malformed", "${canonical}/completion-control.json",
                identity, executor: malformedRunner)
            var malformed = ""
            try { _ = executeTeacherAssetFixtureBundle([s2Fixtures()[0]], malformedExecutor,
                buildTeacherAssetValidationTarget("rules", "malformed-bound", "none", identity)) }
            catch (e: Exception) { malformed = e.message }
            @Expect(malformed, "malformed_json")

            Directory.create(Path("${root}/workspace-duplicate-terminal"), recursive: true)
            let duplicateRunner = R6StudentVerifierRunner(); duplicateRunner.duplicateTerminal = true
            let duplicateExecutor = StudentCompletionNonHumanEvalExecutor(runtime, canonical,
                "${canonical}/workspace-duplicate-terminal", "${canonical}/completion-control.json",
                identity, executor: duplicateRunner)
            var duplicate = ""
            try { _ = executeTeacherAssetFixtureBundle([s2Fixtures()[0]], duplicateExecutor,
                buildTeacherAssetValidationTarget("rules", "duplicate-terminal", "none", identity)) }
            catch (e: Exception) { duplicate = e.message }
            @Expect(duplicate, "candidate_test_evidence_invalid")

            Directory.create(Path("${root}/workspace-trailing-terminal"), recursive: true)
            let trailingRunner = R6StudentVerifierRunner(); trailingRunner.trailingAfterTerminal = true
            let trailingExecutor = StudentCompletionNonHumanEvalExecutor(runtime, canonical,
                "${canonical}/workspace-trailing-terminal", "${canonical}/completion-control.json",
                identity, executor: trailingRunner)
            var trailing = ""
            try { _ = executeTeacherAssetFixtureBundle([s2Fixtures()[0]], trailingExecutor,
                buildTeacherAssetValidationTarget("rules", "trailing-terminal", "none", identity)) }
            catch (e: Exception) { trailing = e.message }
            @Expect(trailing, "candidate_test_evidence_invalid")

            Directory.create(Path("${root}/workspace-over-budget"), recursive: true)
            let verboseRunner = R6StudentVerifierRunner(); verboseRunner.streamArray = true
            verboseRunner.streamPaddingSize = 70000
            let verboseExecutor = StudentCompletionNonHumanEvalExecutor(runtime, canonical,
                "${canonical}/workspace-over-budget", "${canonical}/completion-control.json",
                identity, executor: verboseRunner)
            let verboseResult = executeTeacherAssetFixtureBundle([s2Fixtures()[0]], verboseExecutor,
                buildTeacherAssetValidationTarget("rules", "over-budget", "none", identity))
            @Expect(verboseResult.size, Int64(1))
            @Expect(verboseResult[0].actualEvidence, "positive_passed")

            // SVTB-UT/POS/HIST: the previously observed 1,697,297-byte Claude stream
            // remains bounded and is parsed through the unchanged terminal/model contract.
            Directory.create(Path("${root}/workspace-observed-response"), recursive: true)
            let observedRunner = R6StudentVerifierRunner(); observedRunner.streamArray = true
            observedRunner.streamPaddingSize = 1697297
            let observedExecutor = StudentCompletionNonHumanEvalExecutor(runtime, canonical,
                "${canonical}/workspace-observed-response", "${canonical}/completion-control.json",
                identity, executor: observedRunner)
            let observedResult = executeTeacherAssetFixtureBundle([s2Fixtures()[0]], observedExecutor,
                buildTeacherAssetValidationTarget("rules", "observed-response", "none", identity))
            @Expect(observedResult.size, Int64(1))
            @Expect(observedResult[0].actualEvidence, "positive_passed")

            // SVTB-UT/BND/POS/NEG: the real GLM-5.2 65,536-token telemetry stream fits
            // the CKB-aligned audit envelope; the first byte beyond 32 MiB remains rejected
            // without allocating an over-limit response in the 64 MiB test process.
            @Expect(teacherStudentValidationResponseWithinBudget(13073134), true)
            @Expect(teacherStudentValidationResponseWithinBudget(33554432), true)
            @Expect(teacherStudentValidationResponseWithinBudget(33554433), false)
            @Expect(teacherStudentValidationResponseWithinBudget(-1), false)

            Directory.create(Path("${root}/workspace-thinking-telemetry"), recursive: true)
            let telemetryRunner = R6StudentVerifierRunner(); telemetryRunner.thinkingTelemetryFrames = 3
            let telemetryExecutor = StudentCompletionNonHumanEvalExecutor(runtime, canonical,
                "${canonical}/workspace-thinking-telemetry", "${canonical}/completion-control.json",
                identity, executor: telemetryRunner)
            let telemetryResult = executeTeacherAssetFixtureBundle([s2Fixtures()[0]], telemetryExecutor,
                buildTeacherAssetValidationTarget("rules", "thinking-telemetry", "none", identity))
            @Expect(telemetryResult[0].actualEvidence, "positive_passed")

            Directory.create(Path("${root}/workspace-trailing-thinking-telemetry"), recursive: true)
            let trailingTelemetryRunner = R6StudentVerifierRunner()
            trailingTelemetryRunner.thinkingTelemetryFrames = 1
            trailingTelemetryRunner.trailingThinkingAfterTerminal = true
            let trailingTelemetryExecutor = StudentCompletionNonHumanEvalExecutor(runtime, canonical,
                "${canonical}/workspace-trailing-thinking-telemetry", "${canonical}/completion-control.json",
                identity, executor: trailingTelemetryRunner)
            var trailingTelemetryDiagnostic = ""
            try { _ = executeTeacherAssetFixtureBundle([s2Fixtures()[0]], trailingTelemetryExecutor,
                buildTeacherAssetValidationTarget("rules", "trailing-thinking-telemetry", "none", identity)) }
            catch (e: Exception) { trailingTelemetryDiagnostic = e.message }
            @Expect(trailingTelemetryDiagnostic, "candidate_test_evidence_invalid")

            Directory.create(Path("${root}/workspace-invalid-nested"), recursive: true)
            let nestedRunner = R6StudentVerifierRunner(); nestedRunner.invalidNestedEvidence = true
            let nestedExecutor = StudentCompletionNonHumanEvalExecutor(runtime, canonical,
                "${canonical}/workspace-invalid-nested", "${canonical}/completion-control.json",
                identity, executor: nestedRunner)
            var nested = ""
            try { _ = executeTeacherAssetFixtureBundle([s2Fixtures()[0]], nestedExecutor,
                buildTeacherAssetValidationTarget("rules", "invalid-nested", "none", identity)) }
            catch (e: Exception) { nested = e.message }
            @Expect(nested, "candidate_test_evidence_invalid")

            for ((mode, expected) in [("duplicate", "candidate_test_evidence_invalid"),
                ("extra", "candidate_test_evidence_invalid"),
                ("tool", "candidate_test_evidence_invalid"),
                ("wrong-subtype", "candidate_test_evidence_invalid"),
                ("wrong-model", "student_validation_identity_mismatch"),
                ("wrapped-extra-wrapper", "candidate_test_evidence_invalid"),
                ("wrapped-extra-arguments", "candidate_test_evidence_invalid"),
                ("wrapped-input", "candidate_test_evidence_invalid"),
                ("wrapped-wrong-name", "candidate_test_evidence_invalid"),
                ("wrapped-multiple", "candidate_test_evidence_invalid"),
                ("wrapped-malformed", "candidate_test_evidence_invalid"),
                ("wrapped-empty", "candidate_test_evidence_invalid"),
                ("wrapped-wrong-model", "student_validation_identity_mismatch")]) {
                Directory.create(Path("${root}/workspace-fallback-${mode}"), recursive: true)
                let fallbackRunner = R6StudentVerifierRunner(); fallbackRunner.structuredFallbackMode = mode
                let fallbackExecutor = StudentCompletionNonHumanEvalExecutor(runtime, canonical,
                    "${canonical}/workspace-fallback-${mode}", "${canonical}/completion-control.json",
                    identity, executor: fallbackRunner)
                var fallbackDiagnostic = ""
                try { _ = executeTeacherAssetFixtureBundle([s2Fixtures()[0]], fallbackExecutor,
                    buildTeacherAssetValidationTarget("rules", "fallback-${mode}", "none", identity)) }
                catch (e: Exception) { fallbackDiagnostic = e.message }
                @Expect(fallbackDiagnostic, expected)
            }
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }

    @TestCase public func failureAssetFixtureResultsComeOnlyFromExecutor(): Unit {
        let results = executeTeacherAssetFixtureBundle(s2Fixtures(), FakeTeacherAssetFixtureExecutor())
        @Expect(results.size, 4)
        for (result in results) {
            @Expect(result.passed, true)
            @Expect(renderTeacherAssetFixtureExecution(result).contains("\"executorKind\":\"fake_contract\""), true)
            let files = teacherAssetFixtureExecutionFiles(result, "fixture")
            @Expect(files[1].content, result.fixture.expectedEvidence + "\n")
            @Expect(files[2].content, result.actualEvidence + "\n")
            @Expect(files[3].content, result.transcript + "\n")
        }
        let base = results[0]; let transcript = "normalized transcript\r\n\n"
        let suffixed = TeacherAssetFixtureExecution(base.fixture, base.fixtureHash, base.executorKind,
            base.providerIdentityHash, base.modelVersion, base.actualEvidence,
            "sha256:${teacherStableHash(teacherTranscriptSemantic(transcript))}",
            base.exitCode, base.passed,
            transcript: transcript)
        @Expect(teacherAssetFixtureExecutionFiles(suffixed, "fixture")[3].content,
            "normalized transcript\n")
        let invalidFixture = TeacherAssetFixture("invalid-line-ending", "unit",
            "non_humaneval_experiment", "input", "expected\n")
        let invalidExecution = TeacherAssetFixtureExecution(invalidFixture,
            teacherAssetFixtureHash(invalidFixture), "fake_contract", base.providerIdentityHash,
            base.modelVersion, "expected\n",
            "sha256:${teacherStableHash(teacherTranscriptSemantic("transcript"))}",
            0, true, transcript: "transcript")
        var lineEndingDiagnostic = ""
        try { _ = teacherAssetFixtureExecutionFiles(invalidExecution, "fixture") }
        catch (e: Exception) { lineEndingDiagnostic = e.message }
        @Expect(lineEndingDiagnostic, "candidate_test_evidence_invalid")
        let failed = executeTeacherAssetFixtureBundle([s2Fixtures()[0]], S2FailingFixtureExecutor())
        @Expect(failed[0].passed, false)
        @Expect(renderTeacherAssetFixtureExecution(failed[0]).contains("\"passed\":false"), true)
        var benchmarkRejected = ""
        try { _ = executeTeacherAssetFixtureBundle([TeacherAssetFixture("bad", "unit", "non_humaneval_experiment",
            "CJ-HUMANEVAL-007 hidden_test", "passed")], FakeTeacherAssetFixtureExecutor()) }
        catch (e: Exception) { benchmarkRejected = e.message }
        @Expect(benchmarkRejected, "candidate_test_evidence_invalid")
    }
}
