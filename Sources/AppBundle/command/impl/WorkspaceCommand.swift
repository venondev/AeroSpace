import AppKit
import Common
import Foundation

struct WorkspaceCommand: Command {
    let args: WorkspaceCmdArgs
    /*conforms*/ let shouldResetClosedWindowsCache = false

    func run(_ env: CmdEnv, _ io: CmdIo) -> BinaryExitCode { // todo refactor
        guard let target = args.resolveTargetOrReportError(env, io) else { return .fail }
        let focusedWs = target.workspace
        let workspaceName: String
        switch args.target.val {
            case .relative(let nextPrev):
                let workspace = getNextPrevWorkspace(
                    current: focusedWs,
                    isNext: nextPrev == .next,
                    wrapAround: args.wrapAround,
                    stdin: args.useStdin ? io.readStdin() : nil,
                    target: target,
                    allMonitors: args.allMonitors,
                    skipVisible: args.skipVisible,
                )
                guard let workspace = workspace.getOrNil(appendErrorTo: &io.stderr) else { return .fail }
                if args.allMonitors {
                    if workspace == focusedWs { return .succ }
                    return .from(bool: summonWorkspace(workspace, to: focusedWs.workspaceMonitorInfo, io))
                }
                workspaceName = workspace.name
            case .direct(let name):
                workspaceName = name.raw
                if args.autoBackAndForth && focusedWs.name == workspaceName {
                    return WorkspaceBackAndForthCommand(args: WorkspaceBackAndForthCmdArgs(rawArgs: [])).run(env, io)
                }
        }
        if focusedWs.name == workspaceName {
            return switch args.failIfNoop {
                case true: .fail
                case false:
                    .succ(io.err("Workspace '\(workspaceName)' is already focused. Tip: use --fail-if-noop to exit with non-zero code"))
            }
        } else {
            return .from(bool: Workspace.get(byName: workspaceName).focusWorkspace())
        }
    }
}

@MainActor func getNextPrevWorkspace(
    current: Workspace,
    isNext: Bool,
    wrapAround: Bool,
    stdin: String?,
    target: LiveFocus,
    allMonitors: Bool = false,
    skipVisible: Bool = false,
) -> ResOrStr<Workspace> {
    Result { () throws(String) in
        let stdinWorkspaces: [WorkspaceName] = try stdin?.split(whereSeparator: \.isWhitespace)
            .map { String($0).trim() }
            .filter { !$0.isEmpty }
            .mapAllOrFailure(WorkspaceName.parse)
            .get()
            ?? []
        let currentMonitor = current.workspaceMonitorInfo
        let workspaces: [Workspace] = (
            stdin != nil
                ? stdinWorkspaces.map { Workspace.get(byName: $0.raw) }
                : Workspace.all.filter { allMonitors || $0.workspaceMonitorInfo.rect.topLeftCorner == currentMonitor.rect.topLeftCorner }
                    .toSet()
                    .union([current])
                    .sorted(),
        )
        // Keep the current workspace in the list, so that its position can be found
        .filter { !skipVisible || !$0.isVisible || $0 == current }
        // --all-monitors shows the found workspace on the focused monitor.
        // Skip workspaces that workspace-to-monitor-force-assignment pins to other monitors
        .filter { workspace in
            !allMonitors || workspace == current
                || workspace.forceAssignedMonitorInfo.map { $0.rect.topLeftCorner == currentMonitor.rect.topLeftCorner } ?? true
        }
        if workspaces.isEmpty { throw "The list of workspaces is empty" }
        let index = workspaces.firstIndex(where: { $0 == target.workspace })
            .map { index in isNext ? index + 1 : index - 1 }
            ?? 0
        return wrapAround
            ? try workspaces.get(wrappingIndex: index).toResult("List of workspaces is empty").get()
            : try workspaces.getOrNil(atIndex: index)
                .toResult(
                    index >= workspaces.count
                        ? "Reached the end of the supplied workspaces list"
                        : "Rached the beginning of the supplied workspaces list",
                )
                .get()
    }
}
