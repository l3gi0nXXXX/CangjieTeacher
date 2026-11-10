package cangjie_teacher_test

import cangjie_teacher.*
import std.env.*
import std.fs.*
import std.unittest.testmacro.*

private func inOwnedCaptureTemp(action: (String) -> Unit): Unit {
    let owned = Directory.createTemp(getTempDirectory())
    let previous = getVariable("TMPDIR")
    try {
        setVariable("TMPDIR", owned.toString())
        action(owned.toString())
        @Expect(Directory.isEmpty(owned), true)
    } finally {
        match (previous) {
            case Some(value) => setVariable("TMPDIR", value)
            case None => removeVariable("TMPDIR")
        }
        remove(owned, recursive: true)
    }
}

private func runCapture(root: String, script: String, timeoutMillis!: Int64 = 3000,
    lease!: String = ""): TeacherProcessResult {
    NativeTeacherCommandExecutor().execute(TeacherCommandSpec("/bin/sh", ["-c", script], root,
        timeoutMillis: timeoutMillis, transportLeasePath: lease))
}

@Test public class TeacherProcessCaptureTest {
    @TestCase public func tpc01ShortProcessBothStreams(): Unit {
        inOwnedCaptureTemp({root =>
            var mismatches: Int64 = 0
            for (_ in 0..200) {
                let result = runCapture(root, "printf 'out\\n'; printf 'err\\n' >&2; exit 1")
                if (result.exitCode != 1 || result.output != "out\nerr\n" || result.timedOut) {
                    mismatches += 1
                }
            }
            @Expect(mismatches, 0)
        })
    }
    @TestCase public func tpc02EmptyStreams(): Unit {
        inOwnedCaptureTemp({root =>
            @Expect(runCapture(root, "exit 0").output, "")
            @Expect(runCapture(root, "printf 'only' >&2").output, "only")
            @Expect(runCapture(root, "printf 'only'").output, "only")
        })
    }
    @TestCase public func tpc03ChineseEmojiBothStreams(): Unit {
        inOwnedCaptureTemp({root =>
            let result = NativeTeacherCommandExecutor().execute(TeacherCommandSpec("/bin/sh",
                ["-c", "printf '%s' \"$1\"; printf '%s' \"$2\" >&2", "capture", "中🙂\n", "文🚀\n"], root))
            @Expect(result.exitCode, 0)
            @Expect(result.output, "中🙂\n文🚀\n")
        })
    }
    @TestCase public func tpc04LongAndSplitUtf8Output(): Unit {
        inOwnedCaptureTemp({root =>
            let text = String(Array<Rune>(32769, repeat: r'中')) + "🙂"
            let result = NativeTeacherCommandExecutor().execute(TeacherCommandSpec("/bin/sh",
                ["-c", "printf '%s' \"$1\"; printf '%s' \"$1\" >&2", "capture", text], root))
            @Expect(result.exitCode, 0)
            @Expect(result.output.toArray().size, text.toArray().size * 2)
            @Expect(teacherStableHash(result.output), teacherStableHash(text + text))
        })
    }
    @TestCase public func tpc05InvalidStdoutKeepsStderr(): Unit {
        inOwnedCaptureTemp({root =>
            let result = runCapture(root, "printf '\\377'; printf 'valid-error' >&2")
            @Expect(result.exitCode, 0)
            @Expect(result.output, "invalid_response_encodingvalid-error")
        })
    }
    @TestCase public func tpc06InvalidStderrKeepsStdout(): Unit {
        inOwnedCaptureTemp({root =>
            let result = runCapture(root, "printf 'valid-output'; printf '\\377' >&2")
            @Expect(result.exitCode, 0)
            @Expect(result.output, "valid-outputinvalid_response_encoding")
        })
    }
    @TestCase public func tpc07MalformedJsonStaysText(): Unit {
        inOwnedCaptureTemp({root =>
            let result = NativeTeacherCommandExecutor().execute(TeacherCommandSpec("/bin/sh",
                ["-c", "printf '%s' \"$1\"", "capture", "{bad🙂"], root))
            @Expect(result.exitCode, 0)
            @Expect(result.output, "{bad🙂")
        })
    }
    @TestCase public func tpc08NonzeroExitPreserved(): Unit {
        inOwnedCaptureTemp({root =>
            let result = runCapture(root, "printf 'out'; printf 'err' >&2; exit 7")
            @Expect(result.exitCode, 7)
            @Expect(result.output, "outerr")
            @Expect(result.timedOut, false)
        })
    }
    @TestCase public func tpc09TimeoutAndLeaseRelease(): Unit {
        inOwnedCaptureTemp({root =>
            let lease = root + "/transport.lock"
            let result = runCapture(root, "exec /bin/sleep 2", timeoutMillis: 50, lease: lease)
            @Expect(result.exitCode, 124)
            @Expect(result.timedOut, true)
            @Expect(result.output, "timeout")
            probeTeacherTransportLease(lease)
            remove(Path(lease))
        })
    }
    @TestCase public func tpc10LaunchFailureCleansLease(): Unit {
        inOwnedCaptureTemp({root =>
            let lease = root + "/transport.lock"
            let result = NativeTeacherCommandExecutor().execute(TeacherCommandSpec(root + "/not-present",
                [], root, transportLeasePath: lease))
            @Expect(result.exitCode, 127)
            @Expect(result.output, "process_launch_failed")
            probeTeacherTransportLease(lease)
            remove(Path(lease))
        })
    }
    @TestCase public func tpc11CaptureCreationFailureIsContained(): Unit {
        inOwnedCaptureTemp({root =>
            setVariable("TMPDIR", root + "/not-present")
            try {
                let result = runCapture(root, "printf 'must-not-run'")
                @Expect(result.exitCode, 127)
                @Expect(result.output, "process_launch_failed")
            } finally {
                setVariable("TMPDIR", root)
            }
        })
    }
    @TestCase public func tpc12EnvironmentAndLeaseRemainBound(): Unit {
        inOwnedCaptureTemp({root =>
            let lease = root + "/transport.lock"
            let result = NativeTeacherCommandExecutor().execute(TeacherCommandSpec("/bin/sh",
                ["-c", "printf '%s' \"$CAPTURE_FIXTURE_VALUE\""], root,
                env: [("CAPTURE_FIXTURE_VALUE", "owned🙂")], transportLeasePath: lease))
            @Expect(result.exitCode, 0)
            @Expect(result.output, "owned🙂")
            probeTeacherTransportLease(lease)
            remove(Path(lease))
        })
    }
}
