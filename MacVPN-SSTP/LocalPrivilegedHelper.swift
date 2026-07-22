import Foundation

enum LocalPrivilegedHelper {
    struct CommandResult {
        let output: String
        let error: String
        let exitCode: Int32
    }

    enum HelperError: LocalizedError {
        case invalidLocalUsername
        case installationFailed(String)
        case executionFailed(String)

        var errorDescription: String? {
            switch self {
            case .invalidLocalUsername:
                return "当前 macOS 用户名无法用于安装本地 Helper"
            case .installationFailed(let message), .executionFailed(let message):
                return message
            }
        }
    }

    static let version = "5"
    static let helperPath = "/Library/PrivilegedHelperTools/io.github.evencj11.macvpn-sstp-helper"
    static let logPath = "/var/tmp/io.github.evencj11.macvpn-sstp.log"

    private static let sudoersPath = "/etc/sudoers.d/macvpn-sstp"
    private static let runtimePath = "/Library/MacVPN-SSTP"

    static var isInstalled: Bool {
        let fileManager = FileManager.default
        guard
            fileManager.isExecutableFile(atPath: helperPath),
            let attributes = try? fileManager.attributesOfItem(atPath: helperPath),
            (attributes[.ownerAccountID] as? NSNumber)?.intValue == 0,
            let permissions = (attributes[.posixPermissions] as? NSNumber)?.intValue,
            permissions & 0o022 == 0
        else {
            return false
        }

        let result = runExecutable(path: "/usr/bin/sudo", arguments: ["-n", helperPath, "version"])
        return result.exitCode == 0 && result.output.trimmingCharacters(in: .whitespacesAndNewlines) == version
    }

    static func install(completion: @escaping (Result<Void, Error>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let username = NSUserName()
            guard username.range(of: #"^[A-Za-z0-9._-]+$"#, options: .regularExpression) != nil else {
                completion(.failure(HelperError.invalidLocalUsername))
                return
            }

            let fileManager = FileManager.default
            let temporaryDirectory = fileManager.temporaryDirectory
                .appendingPathComponent("macvpn-helper-\(UUID().uuidString)", isDirectory: true)

            do {
                let runtime = try collectRuntime()
                try fileManager.createDirectory(
                    at: temporaryDirectory,
                    withIntermediateDirectories: false,
                    attributes: [.posixPermissions: 0o700]
                )
                defer { try? fileManager.removeItem(at: temporaryDirectory) }

                let helperURL = temporaryDirectory.appendingPathComponent("macvpn-sstp-helper")
                let sudoersURL = temporaryDirectory.appendingPathComponent("macvpn-sstp-sudoers")
                try helperSource.write(to: helperURL, atomically: true, encoding: .utf8)
                try fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: helperURL.path)

                let sudoers = "\(username) ALL=(root) NOPASSWD: \(helperPath) version, \(helperPath) connect *, \(helperPath) routes *, \(helperPath) disconnect\n"
                try sudoers.write(to: sudoersURL, atomically: true, encoding: .utf8)
                try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: sudoersURL.path)

                var commands = [
                    "/bin/mkdir -p /Library/PrivilegedHelperTools /etc/sudoers.d",
                    "/usr/bin/install -o root -g wheel -m 755 \(shellQuoted(helperURL.path)) \(shellQuoted(helperPath))",
                    "/bin/rm -rf \(shellQuoted(runtimePath))",
                    "/bin/mkdir -m 755 \(shellQuoted(runtimePath))",
                    "/bin/mkdir -m 755 \(shellQuoted(runtimePath + "/lib"))"
                ]

                for file in runtime.files {
                    commands.append("/usr/bin/install -o root -g wheel -m 755 \(shellQuoted(file.sourcePath)) \(shellQuoted(file.destinationPath))")
                }
                for file in runtime.files {
                    for dependency in file.dependencies {
                        if let destination = runtime.destinationBySource[dependency.resolvedPath] {
                            commands.append("/usr/bin/install_name_tool -change \(shellQuoted(dependency.loadPath)) \(shellQuoted(destination)) \(shellQuoted(file.destinationPath))")
                        }
                    }
                    if file.destinationPath != runtime.clientDestination {
                        commands.append("/usr/bin/install_name_tool -id \(shellQuoted(file.destinationPath)) \(shellQuoted(file.destinationPath))")
                    }
                    commands.append("/usr/bin/codesign --force --sign - \(shellQuoted(file.destinationPath))")
                }
                commands.append(contentsOf: [
                    "/usr/sbin/visudo -cf \(shellQuoted(sudoersURL.path))",
                    "/usr/bin/install -o root -g wheel -m 440 \(shellQuoted(sudoersURL.path)) \(shellQuoted(sudoersPath))"
                ])
                let command = commands.joined(separator: " && ")

                let script = "do shell script \(appleScriptStringLiteral(command)) with administrator privileges"
                var error: NSDictionary?
                guard let scriptObject = NSAppleScript(source: script) else {
                    completion(.failure(HelperError.installationFailed("无法创建 Helper 安装脚本")))
                    return
                }

                _ = scriptObject.executeAndReturnError(&error)
                if let error {
                    let message = error["NSAppleScriptErrorMessage"] as? String ?? "安装被取消或失败"
                    completion(.failure(HelperError.installationFailed(message)))
                } else if isInstalled {
                    completion(.success(()))
                } else {
                    completion(.failure(HelperError.installationFailed("Helper 安装完成，但安全校验未通过")))
                }
            } catch {
                completion(.failure(error))
            }
        }
    }

    static func run(arguments: [String]) -> Result<CommandResult, Error> {
        guard isInstalled else {
            return .failure(HelperError.executionFailed("本地 Helper 尚未安装"))
        }

        let result = runExecutable(path: "/usr/bin/sudo", arguments: ["-n", helperPath] + arguments)
        guard result.exitCode == 0 else {
            let message = result.error.isEmpty ? result.output : result.error
            return .failure(HelperError.executionFailed(message.trimmingCharacters(in: .whitespacesAndNewlines)))
        }
        return .success(result)
    }

    private static func runExecutable(path: String, arguments: [String]) -> CommandResult {
        let process = Process()
        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return CommandResult(output: "", error: error.localizedDescription, exitCode: -1)
        }

        let output = String(data: outputPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let error = String(data: errorPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return CommandResult(output: output, error: error, exitCode: process.terminationStatus)
    }

    private struct RuntimeDependency {
        let loadPath: String
        let resolvedPath: String
    }

    private struct RuntimeFile {
        let sourcePath: String
        let destinationPath: String
        let dependencies: [RuntimeDependency]
    }

    private struct RuntimeBundle {
        let files: [RuntimeFile]
        let destinationBySource: [String: String]
        let clientDestination: String
    }

    private static func collectRuntime() throws -> RuntimeBundle {
        let candidates = [
            "/opt/homebrew/sbin/sstpc", "/usr/local/sbin/sstpc",
            "/opt/homebrew/bin/sstpc", "/usr/local/bin/sstpc",
            "/usr/local/sbin/sstp-client", "/usr/local/bin/sstp-client"
        ]
        guard let clientPath = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            throw HelperError.installationFailed("找不到 sstp-client，请先安装依赖")
        }

        let resolvedClient = URL(fileURLWithPath: clientPath).resolvingSymlinksInPath().path
        var pending = [resolvedClient]
        var dependencyMap: [String: [RuntimeDependency]] = [:]
        var seen = Set<String>()

        while let source = pending.popLast() {
            guard seen.insert(source).inserted else { continue }
            let result = runExecutable(path: "/usr/bin/otool", arguments: ["-L", source])
            guard result.exitCode == 0 else {
                throw HelperError.installationFailed("无法检查 SSTP 运行库: \(result.error)")
            }

            let dependencies = result.output.split(separator: "\n").dropFirst().compactMap { line -> RuntimeDependency? in
                guard let loadPath = line.trimmingCharacters(in: .whitespaces).split(separator: " ").first.map(String.init) else {
                    return nil
                }
                guard loadPath.hasPrefix("/usr/local/") || loadPath.hasPrefix("/opt/homebrew/") else {
                    return nil
                }
                let resolved = URL(fileURLWithPath: loadPath).resolvingSymlinksInPath().path
                guard FileManager.default.fileExists(atPath: resolved) else { return nil }
                return RuntimeDependency(loadPath: loadPath, resolvedPath: resolved)
            }
            dependencyMap[source] = dependencies
            pending.append(contentsOf: dependencies.map(\.resolvedPath))
        }

        var destinations: [String: String] = [:]
        var usedNames = Set<String>()
        for source in seen.sorted() {
            let isClient = source == resolvedClient
            let name = isClient ? "sstpc" : URL(fileURLWithPath: source).lastPathComponent
            guard usedNames.insert(name).inserted else {
                throw HelperError.installationFailed("SSTP 运行库文件名冲突: \(name)")
            }
            destinations[source] = isClient ? runtimePath + "/sstpc" : runtimePath + "/lib/" + name
        }

        let files = seen.sorted().compactMap { source -> RuntimeFile? in
            guard let destination = destinations[source] else { return nil }
            return RuntimeFile(
                sourcePath: source,
                destinationPath: destination,
                dependencies: dependencyMap[source] ?? []
            )
        }
        guard let clientDestination = destinations[resolvedClient] else {
            throw HelperError.installationFailed("无法准备 SSTP 客户端运行环境")
        }
        return RuntimeBundle(files: files, destinationBySource: destinations, clientDestination: clientDestination)
    }

    private static func shellQuoted(_ value: String) -> String {
        "'\(value.replacingOccurrences(of: "'", with: "'\"'\"'"))'"
    }

    private static func appleScriptStringLiteral(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }

    private static let helperSource = #"""
#!/bin/sh
set -eu

PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
umask 077

VERSION="5"
PID_FILE="/var/run/io.github.evencj11.macvpn-sstp.pid"
LOG_FILE="/var/tmp/io.github.evencj11.macvpn-sstp.log"
CLIENT="/Library/MacVPN-SSTP/sstpc"
PRIV_DIR="/var/run/io.github.evencj11.macvpn-sstpc"
ROUTES_FILE="/var/run/io.github.evencj11.macvpn-sstp.routes"

fail() {
    echo "macvpn helper: $1" >&2
    exit 1
}

valid_ipv4() {
    printf '%s\n' "$1" | /usr/bin/awk -F. '
        NF != 4 { exit 1 }
        { for (i = 1; i <= 4; i++) if ($i !~ /^[0-9]+$/ || $i < 0 || $i > 255) exit 1 }
    '
}

valid_cidr() {
    address=${1%/*}
    prefix=${1#*/}
    [ "$address" != "$1" ] || return 1
    valid_ipv4 "$address" || return 1
    case "$prefix" in *[!0-9]*|'') return 1 ;; esac
    [ "$prefix" -ge 0 ] && [ "$prefix" -le 32 ]
}

managed_pid() {
    [ -f "$PID_FILE" ] || return 1
    pid=$(/bin/cat "$PID_FILE" 2>/dev/null || true)
    case "$pid" in *[!0-9]*|'') return 1 ;; esac
    command=$(/bin/ps -p "$pid" -o comm= 2>/dev/null || true)
    case "$command" in */sstpc|*/sstp-client|sstpc|sstp-client) return 0 ;; esac
    return 1
}

remove_routes() {
    if [ -f "$ROUTES_FILE" ]; then
        while IFS= read -r network; do
            valid_cidr "$network" && /sbin/route -n delete -net "$network" >/dev/null 2>&1 || true
        done < "$ROUTES_FILE"
    fi
    /bin/rm -f "$ROUTES_FILE"
}

case "${1:-}" in
    version)
        [ "$#" -eq 1 ] || fail "invalid version arguments"
        echo "$VERSION"
        ;;
    connect)
        [ "$#" -eq 5 ] || fail "invalid connect arguments"
        server=$2
        username=$3
        password=$4
        owner_pid=$5
        [ -n "$username" ] && [ -n "$password" ] || fail "empty credentials"
        [ "${#username}" -le 512 ] && [ "${#password}" -le 4096 ] || fail "credentials too long"
        printf '%s\n' "$server" | /usr/bin/grep -Eq '^[A-Za-z0-9.-]+(:[0-9]{1,5})?$' || fail "invalid server address"
        case "$owner_pid" in *[!0-9]*|'') fail "invalid app process" ;; esac
        owner_uid=$(/bin/ps -p "$owner_pid" -o uid= 2>/dev/null | /usr/bin/tr -d ' ')
        [ -n "${SUDO_UID:-}" ] && [ "$owner_uid" = "$SUDO_UID" ] || fail "invalid app process owner"
        managed_pid && fail "a managed VPN connection is already running"

        [ -x "$CLIENT" ] || fail "protected sstp-client runtime is not installed"
        owner=$(/usr/bin/stat -f '%u' "$CLIENT")
        mode=$(/usr/bin/stat -f '%Lp' "$CLIENT")
        [ "$owner" = "0" ] || fail "invalid sstp-client runtime owner"
        case "$mode" in 555|755) ;; *) fail "unsafe sstp-client runtime permissions" ;; esac

        if [ ! -e /etc/ppp/options ]; then
            /bin/mkdir -p /etc/ppp
            /usr/bin/install -o root -g wheel -m 644 /dev/null /etc/ppp/options
        fi
        /bin/mkdir -p "$PRIV_DIR"
        /usr/sbin/chown root:wheel "$PRIV_DIR"
        /bin/chmod 700 "$PRIV_DIR"

        : > "$LOG_FILE"
        if [ -n "${SUDO_UID:-}" ]; then /usr/sbin/chown "$SUDO_UID" "$LOG_FILE"; fi
        /bin/chmod 600 "$LOG_FILE"
        /usr/bin/nohup "$CLIENT" --cert-warn --log-level 4 --log-stderr --priv-dir "$PRIV_DIR" --user "$username" --password "$password" "$server" debug logfd 2 usepeerdns noipdefault >> "$LOG_FILE" 2>&1 < /dev/null &
        vpn_pid=$!
        echo "$vpn_pid" > "$PID_FILE"

        (
            trap '' HUP
            while /bin/kill -0 "$owner_pid" >/dev/null 2>&1; do /bin/sleep 2; done
            if managed_pid && [ "$(/bin/cat "$PID_FILE")" = "$vpn_pid" ]; then
                /usr/bin/pkill -TERM -P "$vpn_pid" >/dev/null 2>&1 || true
                /bin/kill -TERM "$vpn_pid" >/dev/null 2>&1 || true
                /bin/rm -f "$PID_FILE"
                remove_routes
            fi
        ) >/dev/null 2>&1 < /dev/null &

        echo "$vpn_pid"
        ;;
    routes)
        [ "$#" -ge 3 ] || fail "invalid routes arguments"
        gateway=$2
        valid_ipv4 "$gateway" || fail "invalid VPN gateway"
        shift 2
        remove_routes
        : > "$ROUTES_FILE"
        for network in "$@"; do
            valid_cidr "$network" || fail "invalid route"
            /sbin/route -n delete -net "$network" >/dev/null 2>&1 || true
            /sbin/route -n add -net "$network" "$gateway"
            printf '%s\n' "$network" >> "$ROUTES_FILE"
        done
        ;;
    disconnect)
        [ "$#" -eq 1 ] || fail "invalid disconnect arguments"
        if managed_pid; then
            pid=$(/bin/cat "$PID_FILE")
            /usr/bin/pkill -TERM -P "$pid" >/dev/null 2>&1 || true
            /bin/kill -TERM "$pid" >/dev/null 2>&1 || true
        fi
        /bin/rm -f "$PID_FILE"
        remove_routes
        ;;
    *)
        fail "unsupported operation"
        ;;
esac
"""#
}
