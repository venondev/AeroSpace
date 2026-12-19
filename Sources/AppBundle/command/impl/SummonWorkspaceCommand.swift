import AppKit
import Common

struct SummonWorkspaceCommand: Command {
    let args: SummonWorkspaceCmdArgs
    /*conforms*/ let shouldResetClosedWindowsCache = true

    func run(_ env: CmdEnv, _ io: CmdIo) -> BinaryExitCode {
        let workspace = Workspace.get(byName: args.target.val.raw)
        let monitor = globalFocus.workspace.workspaceMonitorInfo
        if monitor.visibleWorkspace == workspace {
            return switch args.failIfNoop {
                case true: .fail
                case false:
                    .succ(io.err("Workspace '\(workspace.name)' is already visible on the focused monitor. Tip: use --fail-if-noop to exit with non-zero code"))
            }
        }
        return .from(bool: summonWorkspace(workspace, to: monitor, swap: args.swap, io))
    }
}

/// Show `workspace` on `monitor` and focus it. If `workspace` was visible on another monitor,
/// that monitor gets a stub workspace, or, if `swap` is true, the workspace previously visible on `monitor`.
@MainActor func summonWorkspace(_ workspace: Workspace, to monitor: MonitorInfo, swap: Bool = false, _ io: CmdIo) -> Bool {
    let prevMonitor = workspace.isVisible ? workspace.workspaceMonitorInfo : nil
    // herbstluftwm-like swap_monitors_to_get_tag: the focused monitor's workspace goes to the monitor we take the workspace from
    let workspaceToSwap = swap ? monitor.visibleWorkspace : nil
    if monitor.setVisibleWorkspace(workspace) {
        if let prevMonitor, prevMonitor.rect.topLeftCorner != monitor.rect.topLeftCorner {
            // workspace-to-monitor-force-assignment may disallow the swap. Fall back to the stub in that case
            let swapped = workspaceToSwap.map { prevMonitor.setVisibleWorkspace($0) } == true
            if !swapped {
                let stubWorkspace = getStubWorkspace(for: prevMonitor)
                check(
                    prevMonitor.setVisibleWorkspace(stubWorkspace),
                    "getStubWorkspace generated incompatible stub workspace (\(stubWorkspace)) for the monitor (\(prevMonitor)",
                )
            }
        }
        return workspace.focusWorkspace()
    } else {
        io.err("Can't move workspace '\(workspace.name)' to monitor '\(monitor.name)'. workspace-to-monitor-force-assignment doesn't allow it")
        return false
    }
}
