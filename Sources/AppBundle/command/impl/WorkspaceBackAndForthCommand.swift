import AppKit
import Common

struct WorkspaceBackAndForthCommand: Command {
    let args: WorkspaceBackAndForthCmdArgs
    /*conforms*/ let shouldResetClosedWindowsCache = false

    func run(_ env: CmdEnv, _ io: CmdIo) -> BinaryExitCode {
        if args.perMonitor {
            let monitor = globalFocus.workspace.workspaceMonitorInfo
            let container = monitor.toMonitorOrRearrangeMonitors().getWorkspacesContainerOrCreate()
            guard let prevName = container.prevVisibleWorkspaceName, prevName != monitor.visibleWorkspace.name else {
                return .fail(io.err("There is no previously visible workspace on the focused monitor"))
            }
            return .from(bool: summonWorkspace(Workspace.get(byName: prevName), to: monitor, io))
        }
        return .from(bool: prevFocusedWorkspace?.focusWorkspace() == true)
    }
}
