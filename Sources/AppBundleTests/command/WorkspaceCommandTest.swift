@testable import AppBundle
import Common
import Testing

@MainActor
@Suite(.serializedGlobally)
struct WorkspaceCommandTest {
    init() {
        setUpWorkspacesForTests()
        _prevFocusedWorkspaceName = nil
    }

    @Test func testParseWorkspaceCommand() {
        testParseCommandFail("workspace my mail", msg: "ERROR: Unknown argument 'mail'", exitCode: 2)
        testParseCommandFail("workspace 'my mail'", msg: "ERROR: Whitespace characters are forbidden in workspace names", exitCode: 2)
        assertEquals(parseCommand("workspace").errorOrNil, "ERROR: Argument '(<workspace-name>|next|prev)' is mandatory")
        testParseSingleCommandSucc("workspace next", WorkspaceCmdArgs(target: .relative(.next)))
        testParseSingleCommandSucc("workspace --auto-back-and-forth W", WorkspaceCmdArgs(target: .direct(.parse("W").getOrDie()), autoBackAndForth: true))
        assertEquals(parseCommand("workspace --wrap-around W").errorOrNil, "--wrapAround requires using (next|prev) argument")
        assertEquals(parseCommand("workspace --auto-back-and-forth next").errorOrNil, "--auto-back-and-forth is incompatible with (next|prev)")
        testParseSingleCommandSucc("workspace next --wrap-around", WorkspaceCmdArgs(target: .relative(.next), wrapAround: true))
        assertEquals(parseCommand("workspace --stdin foo").errorOrNil, "--stdin and --no-stdin require using (next|prev) argument")
        testParseSingleCommandSucc("workspace --stdin next", WorkspaceCmdArgs(target: .relative(.next)).with(\.commonState.explicitStdinFlag, true))
        testParseSingleCommandSucc("workspace --no-stdin next", WorkspaceCmdArgs(target: .relative(.next)).with(\.commonState.explicitStdinFlag, false))
    }

    @Test func testParseDoubleDash() {
        testParseSingleCommandSucc("workspace -- foo", WorkspaceCmdArgs(target: .direct(.parse("foo").getOrDie())))
        assertEquals(parseCommand("workspace -- next").errorOrNil, "ERROR: 'next' is a reserved workspace name")
        assertEquals(parseCommand("workspace --").errorOrNil, "ERROR: Argument \'(<workspace-name>|next|prev)\' is mandatory")
        testParseSingleCommandSucc(
            "workspace --auto-back-and-forth -- foo",
            WorkspaceCmdArgs(target: .direct(.parse("foo").getOrDie()), autoBackAndForth: true),
        )
        assertEquals(parseCommand("workspace -- foo --fail-if-noop").errorOrNil, "ERROR: Unknown argument '--fail-if-noop'")
        assertEquals(parseCommand("workspace -- --help").errorOrNil, "ERROR: Workspace names starting with dash are disallowed")
    }

    @Test func testDirect_focusDifferentWorkspace() async {
        assertTrue(Workspace.get(byName: "a").focusWorkspace())

        let result = await parseCommand("workspace b").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 0)
        assertEquals(result.stdout, [])
        assertEquals(result.stderr, [])
        assertEquals(globalFocus.workspace.name, "b")
    }

    @Test func testDirect_alreadyFocused_succWithMessage() async {
        assertTrue(Workspace.get(byName: "a").focusWorkspace())

        let result = await parseCommand("workspace a").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 0)
        assertEquals(result.stdout, [])
        assertEquals(result.stderr, ["Workspace 'a' is already focused. Tip: use --fail-if-noop to exit with non-zero code"])
        assertEquals(globalFocus.workspace.name, "a")
    }

    @Test func testDirect_alreadyFocused_failIfNoop_fails() async {
        assertTrue(Workspace.get(byName: "a").focusWorkspace())

        let result = await parseCommand("workspace --fail-if-noop a").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 2)
        assertEquals(result.stdout, [])
        assertEquals(result.stderr, [])
        assertEquals(globalFocus.workspace.name, "a")
    }

    @Test func testAutoBackAndForth_alreadyFocused_focusesPrev() async {
        // Make "b" alive so it can be focused as the back-and-forth target.
        _ = Workspace.get(byName: "b")
        assertTrue(Workspace.get(byName: "a").focusWorkspace())
        _prevFocusedWorkspaceName = "b"

        let result = await parseCommand("workspace --auto-back-and-forth a").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 0)
        assertEquals(globalFocus.workspace.name, "b")
    }

    @Test func testAutoBackAndForth_alreadyFocused_noPrev_fails() async {
        assertTrue(Workspace.get(byName: "a").focusWorkspace())
        // _prevFocusedWorkspaceName is nil from setUp — WorkspaceBackAndForthCommand has nothing to focus.

        let result = await parseCommand("workspace --auto-back-and-forth a").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 2)
        assertEquals(globalFocus.workspace.name, "a")
    }

    @Test func testAutoBackAndForth_differentWorkspace_focusesTarget() async {
        assertTrue(Workspace.get(byName: "a").focusWorkspace())
        // --auto-back-and-forth only kicks in when the target equals the focused workspace.
        // Otherwise it's a regular direct focus.
        _prevFocusedWorkspaceName = "c" // should be ignored

        let result = await parseCommand("workspace --auto-back-and-forth b").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 0)
        assertEquals(globalFocus.workspace.name, "b")
    }

    @Test func testRelativeNext_stdin() async {
        assertTrue(Workspace.get(byName: "a").focusWorkspace())

        let result = await parseCommand("workspace --stdin next").cmdOrDie.run(.defaultEnv, CmdStdin("a\nb\nc\n"))
        assertEquals(result.exitCode.rawValue, 0)
        assertEquals(globalFocus.workspace.name, "b")
    }

    @Test func testRelativePrev_stdin() async {
        assertTrue(Workspace.get(byName: "b").focusWorkspace())

        let result = await parseCommand("workspace --stdin prev").cmdOrDie.run(.defaultEnv, CmdStdin("a\nb\nc\n"))
        assertEquals(result.exitCode.rawValue, 0)
        assertEquals(globalFocus.workspace.name, "a")
    }

    @Test func testRelativeNext_wrapAround_stdin() async {
        assertTrue(Workspace.get(byName: "c").focusWorkspace())

        let result = await parseCommand("workspace --wrap-around --stdin next").cmdOrDie.run(.defaultEnv, CmdStdin("a\nb\nc\n"))
        assertEquals(result.exitCode.rawValue, 0)
        assertEquals(globalFocus.workspace.name, "a")
    }

    @Test func testRelativePrev_wrapAround_stdin() async {
        assertTrue(Workspace.get(byName: "a").focusWorkspace())

        let result = await parseCommand("workspace --wrap-around --stdin prev").cmdOrDie.run(.defaultEnv, CmdStdin("a\nb\nc\n"))
        assertEquals(result.exitCode.rawValue, 0)
        assertEquals(globalFocus.workspace.name, "c")
    }

    @Test func testRelativeNext_noNext_failsWithoutWrap() async {
        assertTrue(Workspace.get(byName: "c").focusWorkspace())

        // "c" is the last workspace in the stdin list, no wrap-around → cannot resolve next.
        let result = await parseCommand("workspace --stdin next").cmdOrDie.run(.defaultEnv, CmdStdin("a\nb\nc\n"))
        assertEquals(result.exitCode.rawValue, 2)
        assertEquals(globalFocus.workspace.name, "c")
    }

    @Test func testRelativePrev_noPrev_failsWithoutWrap() async {
        assertTrue(Workspace.get(byName: "a").focusWorkspace())

        let result = await parseCommand("workspace --stdin prev").cmdOrDie.run(.defaultEnv, CmdStdin("a\nb\nc\n"))
        assertEquals(result.exitCode.rawValue, 2)
        assertEquals(globalFocus.workspace.name, "a")
    }

    @Test func testRelativeNext_emptyStdin_fails() async {
        assertTrue(Workspace.get(byName: "a").focusWorkspace())

        let result = await parseCommand("workspace --stdin next").cmdOrDie.run(.defaultEnv, CmdStdin(""))
        assertEquals(result.exitCode.rawValue, 2)
        assertEquals(globalFocus.workspace.name, "a")
    }

    @Test func testRelativeNext_currentNotInStdin() async {
        // When current workspace isn't in the stdin list, index defaults to 0, so `next` lands on index 1.
        assertTrue(Workspace.get(byName: "z").focusWorkspace())

        let result = await parseCommand("workspace --stdin next").cmdOrDie.run(.defaultEnv, CmdStdin("a\nb\nc\n"))
        assertEquals(result.exitCode.rawValue, 0)
        assertEquals(globalFocus.workspace.name, "a")
    }

    @Test func testRelativeNext_noStdin_picksFromAllWorkspaces() async {
        // Without --stdin, getNextPrevWorkspace pulls from Workspace.all on the focused monitor.
        _ = Workspace.get(byName: "b") // keep "b" alive in the registry
        _ = Workspace.get(byName: "c")
        assertTrue(Workspace.get(byName: "a").focusWorkspace())

        let result = await parseCommand("workspace next").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 0)
        assertEquals(globalFocus.workspace.name, "b")
    }

    @Test func testParseAllMonitorsAndSkipVisible() {
        testParseSingleCommandSucc(
            "workspace --all-monitors next",
            WorkspaceCmdArgs(target: .relative(.next)).with(\.allMonitors, true),
        )
        testParseSingleCommandSucc(
            "workspace --all-monitors --skip-visible --wrap-around prev",
            WorkspaceCmdArgs(target: .relative(.prev), wrapAround: true).with(\.allMonitors, true).with(\.skipVisible, true),
        )
        testParseSingleCommandSucc(
            "workspace --stdin --skip-visible next",
            WorkspaceCmdArgs(target: .relative(.next)).with(\.commonState.explicitStdinFlag, true).with(\.skipVisible, true),
        )
        assertEquals(parseCommand("workspace --all-monitors W").errorOrNil, "--all-monitors requires using (next|prev) argument")
        assertEquals(parseCommand("workspace --skip-visible W").errorOrNil, "--skip-visible requires using (next|prev) argument")
        assertEquals(parseCommand("workspace --stdin --all-monitors next").errorOrNil, "ERROR: Conflicting flags: --all-monitors, --stdin")
    }

    @Test func testRelativeNext_allMonitors() async {
        _ = Workspace.get(byName: "b")
        _ = Workspace.get(byName: "c")
        assertTrue(Workspace.get(byName: "a").focusWorkspace())

        let result = await parseCommand("workspace --all-monitors next").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 0)
        assertEquals(result.stderr, [])
        assertEquals(globalFocus.workspace.name, "b")
        assertEquals(mainMonitorInfo.visibleWorkspace.name, "b")
    }

    @Test func testRelativePrev_allMonitors_skipVisible_wrapAround() async {
        _ = Workspace.get(byName: "b")
        _ = Workspace.get(byName: "c")
        assertTrue(Workspace.get(byName: "a").focusWorkspace())
        let last = Workspace.all.sorted().last!.name // "a" is the first, so prev wraps around to the last one

        let result = await parseCommand("workspace --all-monitors --skip-visible --wrap-around prev").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 0)
        assertEquals(globalFocus.workspace.name, last)
        assertEquals(mainMonitorInfo.visibleWorkspace.name, last)
    }

    @Test func testRelativeNext_allMonitors_noNext_failsWithoutWrap() async {
        _ = Workspace.get(byName: "a")
        assertTrue(Workspace.get(byName: "z").focusWorkspace())

        let result = await parseCommand("workspace --all-monitors next").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 2)
        assertEquals(globalFocus.workspace.name, "z")
    }

    @Test func testGetNextPrevWorkspace_skipVisible_keepsCurrent() {
        assertTrue(Workspace.get(byName: "b").focusWorkspace())
        // "b" is visible, but it's the current workspace, so it must stay in the list to resolve its position
        let next = getNextPrevWorkspace(
            current: Workspace.get(byName: "b"),
            isNext: true,
            wrapAround: false,
            stdin: "a b c",
            target: globalFocus,
            skipVisible: true,
        )
        assertEquals(next.getOrDie().name, "c")
    }

    @Test func testRelativeNext_allMonitors_skipVisible_twoMonitors() async {
        let left = mainMonitorInfo
        let right = addTestMonitor(name: "Right Test Monitor")
        _ = Workspace.get(byName: "c")
        assertTrue(right.setVisibleWorkspace(Workspace.get(byName: "b")))
        assertTrue(Workspace.get(byName: "a").focusWorkspace())

        // "b" is visible on the right monitor, so it's skipped
        let result = await parseCommand("workspace --all-monitors --skip-visible next").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 0)
        assertEquals(globalFocus.workspace.name, "c")
        assertEquals(left.visibleWorkspace.name, "c")
        assertEquals(right.visibleWorkspace.name, "b")
    }

    @Test func testRelativeNext_allMonitors_twoMonitors_summonsVisible() async {
        let left = mainMonitorInfo
        let right = addTestMonitor(name: "Right Test Monitor")
        _ = Workspace.get(byName: "c")
        assertTrue(right.setVisibleWorkspace(Workspace.get(byName: "b")))
        assertTrue(Workspace.get(byName: "a").focusWorkspace())

        // Without --skip-visible, "b" is taken from the right monitor
        let result = await parseCommand("workspace --all-monitors next").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 0)
        assertEquals(globalFocus.workspace.name, "b")
        assertEquals(left.visibleWorkspace.name, "b")
        assertNotEquals(right.visibleWorkspace.name, "b")
    }

    @Test func testRelativeNext_allMonitors_skipsWorkspacesForceAssignedToOtherMonitors() async {
        let left = mainMonitorInfo
        let right = addTestMonitor(name: "Right Test Monitor")
        config.workspaceToMonitorForceAssignment = ["c": [.sequenceNumber(2)]]
        // Keep the empty workspaces alive when they become invisible, like persistent-workspaces in a real config
        config.persistentWorkspaces = ["a", "b", "c", "d"]
        _ = Workspace.get(byName: "c")
        _ = Workspace.get(byName: "d")
        assertTrue(right.setVisibleWorkspace(Workspace.get(byName: "b")))
        assertTrue(Workspace.get(byName: "a").focusWorkspace())

        // "c" is pinned to the right monitor and can't be shown on the left one, so it's skipped instead of failing
        let next = await parseCommand("workspace --all-monitors --skip-visible --wrap-around next").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(next.exitCode.rawValue, 0)
        assertEquals(left.visibleWorkspace.name, "d")
        assertEquals(right.visibleWorkspace.name, "b")

        let prev = await parseCommand("workspace --all-monitors --skip-visible --wrap-around prev").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(prev.exitCode.rawValue, 0)
        assertEquals(left.visibleWorkspace.name, "a")
    }
}
