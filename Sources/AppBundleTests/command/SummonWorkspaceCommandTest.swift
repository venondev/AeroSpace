@testable import AppBundle
import Common
import Testing

@MainActor
@Suite(.serializedGlobally)
struct SummonWorkspaceCommandTest {
    init() { setUpWorkspacesForTests() }

    @Test func testParse() {
        assertEquals(parseCommand("summon-workspace").errorOrNil, "ERROR: Argument '<workspace>' is mandatory")
        testParseSingleCommandSucc("summon-workspace foo", SummonWorkspaceCmdArgs(rawArgs: []).with(\.target, .initialized(.parse("foo").getOrDie())))
    }

    @Test func testParseDoubleDash() {
        testParseSingleCommandSucc(
            "summon-workspace -- foo",
            SummonWorkspaceCmdArgs(rawArgs: []).with(\.target, .initialized(.parse("foo").getOrDie())),
        )
        testParseSingleCommandSucc(
            "summon-workspace --fail-if-noop -- foo",
            SummonWorkspaceCmdArgs(rawArgs: []).with(\.target, .initialized(.parse("foo").getOrDie())).with(\.failIfNoop, true),
        )
        assertEquals(parseCommand("summon-workspace --").errorOrNil, "ERROR: Argument '<workspace>' is mandatory")
        assertEquals(parseCommand("summon-workspace -- --fail-if-noop").errorOrNil, "ERROR: Workspace names starting with dash are disallowed")
    }

    @Test func testParseSwap() {
        testParseSingleCommandSucc(
            "summon-workspace --swap foo",
            SummonWorkspaceCmdArgs(rawArgs: []).with(\.target, .initialized(.parse("foo").getOrDie())).with(\.swap, true),
        )
        testParseSingleCommandSucc(
            "summon-workspace --swap --fail-if-noop -- foo",
            SummonWorkspaceCmdArgs(rawArgs: []).with(\.target, .initialized(.parse("foo").getOrDie())).with(\.swap, true).with(\.failIfNoop, true),
        )
    }

    @Test func testSwapWorkspacesBetweenMonitors() async {
        let (left, right) = setUpTwoMonitors()

        let result = await parseCommand("summon-workspace --swap b").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 0)
        assertEquals(left.visibleWorkspace.name, "b")
        assertEquals(right.visibleWorkspace.name, "a")
        assertEquals(globalFocus.workspace.name, "b")

        // Swap back
        let result2 = await parseCommand("summon-workspace --swap a").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result2.exitCode.rawValue, 0)
        assertEquals(left.visibleWorkspace.name, "a")
        assertEquals(right.visibleWorkspace.name, "b")
        assertEquals(globalFocus.workspace.name, "a")
    }

    @Test func testNoSwapLeavesStubOnOtherMonitor() async {
        let (left, right) = setUpTwoMonitors()

        let result = await parseCommand("summon-workspace b").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 0)
        assertEquals(left.visibleWorkspace.name, "b")
        assertNotEquals(right.visibleWorkspace.name, "a")
        assertNotEquals(right.visibleWorkspace.name, "b")
        assertEquals(globalFocus.workspace.name, "b")
    }

    @Test func testSwapFallsBackToStubWhenForceAssignmentForbidsIt() async {
        let (left, right) = setUpTwoMonitors()
        config.workspaceToMonitorForceAssignment = ["a": [.sequenceNumber(1)]]

        let result = await parseCommand("summon-workspace --swap b").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 0)
        assertEquals(left.visibleWorkspace.name, "b")
        assertNotEquals(right.visibleWorkspace.name, "a")
        assertEquals(Workspace.get(byName: "a").workspaceMonitorInfo.rect.topLeftCorner, left.rect.topLeftCorner)
        assertEquals(globalFocus.workspace.name, "b")
    }

    @Test func testSwapIsNoopForHiddenWorkspace() async {
        let (left, right) = setUpTwoMonitors()

        let result = await parseCommand("summon-workspace --swap c").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 0)
        assertEquals(left.visibleWorkspace.name, "c")
        assertEquals(right.visibleWorkspace.name, "b")
        assertEquals(globalFocus.workspace.name, "c")
    }
}

/// Workspace "a" is visible and focused on the left (main) monitor, "b" is visible on the right monitor
@MainActor
private func setUpTwoMonitors() -> (left: MonitorInfo, right: MonitorInfo) {
    let left = mainMonitorInfo
    let right = addTestMonitor(name: "Right Test Monitor")
    check(right.setVisibleWorkspace(Workspace.get(byName: "b")))
    check(Workspace.get(byName: "a").focusWorkspace())
    assertEquals(left.visibleWorkspace.name, "a")
    assertEquals(right.visibleWorkspace.name, "b")
    return (left, right)
}
