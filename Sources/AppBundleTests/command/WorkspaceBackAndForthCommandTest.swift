@testable import AppBundle
import Common
import Testing

@MainActor
@Suite(.serializedGlobally)
struct WorkspaceBackAndForthCommandTest {
    init() { setUpWorkspacesForTests() }

    @Test func testParse() {
        testParseSingleCommandSucc("workspace-back-and-forth", WorkspaceBackAndForthCmdArgs(rawArgs: []))
        testParseSingleCommandSucc(
            "workspace-back-and-forth --per-monitor",
            WorkspaceBackAndForthCmdArgs(rawArgs: []).with(\.perMonitor, true),
        )
        assertEquals(parseCommand("workspace-back-and-forth foo").errorOrNil, "ERROR: Unknown argument 'foo'")
    }

    @Test func testPerMonitor_togglesBetweenLastTwoWorkspacesOfMonitor() async {
        assertTrue(Workspace.get(byName: "a").focusWorkspace())
        assertTrue(Workspace.get(byName: "b").focusWorkspace())

        var result = await parseCommand("workspace-back-and-forth --per-monitor").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 0)
        assertEquals(result.stderr, [])
        assertEquals(globalFocus.workspace.name, "a")
        assertEquals(mainMonitorInfo.visibleWorkspace.name, "a")

        result = await parseCommand("workspace-back-and-forth --per-monitor").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 0)
        assertEquals(globalFocus.workspace.name, "b")
        assertEquals(mainMonitorInfo.visibleWorkspace.name, "b")
    }

    @Test func testPerMonitor_noPrev_fails() async {
        mainMonitorInfo.toMonitorOrRearrangeMonitors().getWorkspacesContainerOrCreate().prevVisibleWorkspaceName = nil

        let result = await parseCommand("workspace-back-and-forth --per-monitor").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 2)
        assertEquals(result.stderr, ["There is no previously visible workspace on the focused monitor"])
        assertEquals(globalFocus.workspace.name, "setUpWorkspacesForTests")
    }
}
