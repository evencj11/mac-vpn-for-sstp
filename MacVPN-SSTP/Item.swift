//
//  Item.swift
//  MacVPN-SSTP
//
//  Created by even on 2025/11/28.
//

import Foundation
import Combine

class SSTPManager: ObservableObject {
    static let shared = SSTPManager()

    @Published var isConnected = false
    @Published var statusMessage = "Ready"
    @Published var logs = ""
    @Published var dependenciesInstalled = false
    @Published var isInstallingDependencies = false
    @Published var homebrewInstalled = false
    @Published var sstpClientInstalled = false
    @Published var privilegedHelperInstalled = false
    @Published var isInstallingPrivilegedHelper = false
    
    private var connectionPID: String?
    private var pendingRoutes: [String] = []
    
    private var process: Process?
    private var outputPipe: Pipe?
    private var errorPipe: Pipe?
    
    private static let sstpClientPaths = [
        "/usr/local/sbin/sstpc",
        "/opt/homebrew/sbin/sstpc",
        "/usr/local/bin/sstpc",
        "/opt/homebrew/bin/sstpc",
        "/usr/local/sbin/sstp-client",
        "/usr/local/bin/sstp-client"
    ]
    
    init() {
        checkDependencies()
    }
    
    deinit {
        // Clean up VPN connection when app closes
        if isConnected || connectionPID != nil {
            cleanupConnection()
        }
    }
    
    
    // MARK: - Dependency Management
    
    func checkDependencies() {
        DispatchQueue.global(qos: .userInitiated).async {
            let homebrewInstalled = self.isHomebrewInstalled()
            let sstpInstalled = self.isSstpClientInstalled()
            let helperInstalled = LocalPrivilegedHelper.isInstalled
            
            DispatchQueue.main.async {
                self.homebrewInstalled = homebrewInstalled
                self.sstpClientInstalled = sstpInstalled
                self.privilegedHelperInstalled = helperInstalled
                self.dependenciesInstalled = homebrewInstalled && sstpInstalled
                
                if self.dependenciesInstalled && helperInstalled {
                    self.statusMessage = "就绪"
                } else if !homebrewInstalled {
                    self.statusMessage = "需要安装 Homebrew"
                } else if !sstpInstalled {
                    self.statusMessage = "需要安装 SSTP 客户端"
                } else {
                    self.statusMessage = "需要启用免密码连接"
                }
            }
        }
    }

    func installPrivilegedHelper() {
        guard !isInstallingPrivilegedHelper else { return }
        isInstallingPrivilegedHelper = true
        statusMessage = "正在启用免密码连接..."
        logs += "\n[\(Date())] 正在安装本地特权 Helper...\n"

        LocalPrivilegedHelper.install { result in
            DispatchQueue.main.async {
                self.isInstallingPrivilegedHelper = false
                switch result {
                case .success:
                    self.privilegedHelperInstalled = true
                    self.statusMessage = "就绪"
                    self.logs += "本地 Helper 安装成功。后续连接不再需要输入 Mac 密码。\n"
                case .failure(let error):
                    self.privilegedHelperInstalled = false
                    self.statusMessage = "免密码连接启用失败"
                    self.logs += "Helper 安装失败: \(error.localizedDescription)\n"
                }
            }
        }
    }
    
    func isHomebrewInstalled() -> Bool {
        let brewPaths = ["/usr/local/bin/brew", "/opt/homebrew/bin/brew"]
        return brewPaths.contains { FileManager.default.fileExists(atPath: $0) }
    }
    
    func isSstpClientInstalled() -> Bool {
        return findSSTPClientPath() != nil
    }
    
    func installDependencies() {
        guard !isInstallingDependencies else { return }
        
        homebrewInstalled = isHomebrewInstalled()
        sstpClientInstalled = isSstpClientInstalled()
        dependenciesInstalled = homebrewInstalled && sstpClientInstalled
        
        guard !dependenciesInstalled else {
            statusMessage = "就绪"
            return
        }
        
        isInstallingDependencies = true
        
        if !homebrewInstalled {
            installHomebrew()
        } else if !sstpClientInstalled {
            installSstpClient()
        }
    }
    
    private func installHomebrew() {
        statusMessage = "正在安装 Homebrew..."
        logs += "\n[\(Date())] 开始安装 Homebrew...\n"
        
        let installCommand = #"/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)""#
        let installScript = "do shell script \(appleScriptStringLiteral(installCommand)) with administrator privileges"
        
        DispatchQueue.global(qos: .userInitiated).async {
            var error: NSDictionary?
            if let scriptObject = NSAppleScript(source: installScript) {
                let _ = scriptObject.executeAndReturnError(&error)
                
                DispatchQueue.main.async {
                    if let err = error {
                        let errorMessage = err["NSAppleScriptErrorMessage"] as? String ?? "Unknown error"
                        self.statusMessage = "Homebrew 安装失败"
                        self.logs += "错误: \(errorMessage)\n"
                        self.isInstallingDependencies = false
                    } else {
                        self.logs += "Homebrew 安装成功！\n"
                        self.homebrewInstalled = true
                        // Now install sstp-client
                        self.installSstpClient()
                    }
                }
            }
        }
    }
    
    private func installSstpClient() {
        statusMessage = "正在安装 SSTP 客户端..."
        logs += "\n[\(Date())] 开始安装 sstp-client...\n"
        
        // Determine the correct brew path
        var brewPath = "/usr/local/bin/brew"
        if FileManager.default.fileExists(atPath: "/opt/homebrew/bin/brew") {
            brewPath = "/opt/homebrew/bin/brew"
        }
        
        let installScript = "do shell script \(appleScriptStringLiteral("\(shellQuoted(brewPath)) install sstp-client")) with administrator privileges"
        
        DispatchQueue.global(qos: .userInitiated).async {
            var error: NSDictionary?
            if let scriptObject = NSAppleScript(source: installScript) {
                let _ = scriptObject.executeAndReturnError(&error)
                
                DispatchQueue.main.async {
                    if let err = error {
                        let errorMessage = err["NSAppleScriptErrorMessage"] as? String ?? "Unknown error"
                        self.statusMessage = "SSTP 客户端安装失败"
                        self.logs += "错误: \(errorMessage)\n"
                        self.isInstallingDependencies = false
                    } else {
                        self.logs += "SSTP 客户端安装成功！\n"
                        self.sstpClientInstalled = true
                        self.dependenciesInstalled = true
                        self.statusMessage = "就绪"
                        self.isInstallingDependencies = false
                        
                        // Recheck to update paths
                        self.checkDependencies()
                    }
                }
            }
        }
    }
    
    // MARK: - VPN Connection
    
    func connect(server: String, user: String, pass: String, routes: String) {
        let trimmedServer = server.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedUser = user.trimmingCharacters(in: .whitespacesAndNewlines)
        var normalizedUser = trimmedUser
        while normalizedUser.contains("\\\\") {
            normalizedUser = normalizedUser.replacingOccurrences(of: "\\\\", with: "\\")
        }
        
        guard !trimmedServer.isEmpty, !trimmedUser.isEmpty, !pass.isEmpty else {
            self.statusMessage = "Please enter all fields"
            return
        }

        let parsedRoutes = routes.components(separatedBy: CharacterSet(charactersIn: ",; \t\r\n"))
            .filter { !$0.isEmpty }
        guard parsedRoutes.allSatisfy(Self.isValidIPv4CIDR) else {
            statusMessage = "分流网段格式错误"
            logs += "请输入 IPv4 CIDR，例如 10.0.0.0/8。\n"
            return
        }
        pendingRoutes = Array(Set(parsedRoutes)).sorted()

        guard LocalPrivilegedHelper.isInstalled else {
            privilegedHelperInstalled = false
            statusMessage = "请先启用免密码连接"
            return
        }
        
        self.statusMessage = "Connecting..."
        self.logs += "\n[\(Date())] Starting connection to \(trimmedServer)...\n"
        if normalizedUser != trimmedUser {
            self.logs += "已自动将用户名中的重复反斜线修正为单个域分隔符。\n"
        }
        
        // Reset route configuration flag for new connection
        self.routesConfigured = false
        
        // The installed helper launches only a fixed sstp-client command as root.
        let sstpPath = findSSTPClientPath() ?? "sstpc"
        
        self.logs += "Using sstp-client binary at: \(sstpPath)\n"
        
        let logPath = LocalPrivilegedHelper.logPath
        // Clear old log
        try? FileManager.default.removeItem(atPath: logPath)
        
        // 解析服务器地址和端口
        var serverHost = trimmedServer
        var serverPort: String? = nil
        
        if trimmedServer.contains(":") {
            let components = trimmedServer.split(separator: ":", maxSplits: 1)
            if components.count == 2 {
                serverHost = String(components[0])
                serverPort = String(components[1])
            }
        }
        
        // 尝试解析域名为IP
        // sstp-client 在某些环境下DNS解析可能失败，手动解析IP可以绕过此问题
        let resolvedIP = resolveHostname(serverHost)
        if let ip = resolvedIP {
             self.logs += "域名 '\(serverHost)' 已解析为 IP: \(ip)\n"
             // 使用IP替换域名，但保留端口（如果有）
             serverHost = ip
        } else {
             self.logs += "无法直接解析域名，将尝试让sstp-client解析...\n"
        }
        
        // 重组服务器地址
        var finalAddress = serverHost
        if let port = serverPort {
            finalAddress += ":\(port)"
        }
        
        let redactedCommand = "\(sstpPath) --cert-warn --user \(normalizedUser) --password '***' \(finalAddress) debug usepeerdns noipdefault"
        self.logs += "执行命令: \(redactedCommand)\n"

        DispatchQueue.global(qos: .userInitiated).async {
            let appPID = String(ProcessInfo.processInfo.processIdentifier)
            let result = LocalPrivilegedHelper.run(arguments: ["connect", finalAddress, normalizedUser, pass, appPID])
            switch result {
            case .failure(let error):
                DispatchQueue.main.async {
                    self.statusMessage = "启动失败"
                    self.logs += "Helper 错误: \(error.localizedDescription)\n"

                    if let content = try? String(contentsOfFile: logPath), !content.isEmpty {
                        self.logs += "\n--- SSTP 客户端输出 ---\n\(content)\n----------------------\n"
                    }
                }
            case .success(let commandResult):
                let pidString = commandResult.output.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !pidString.isEmpty else {
                    DispatchQueue.main.async {
                        self.statusMessage = "启动失败"
                        self.logs += "Helper 未返回连接进程 PID。\n"
                    }
                    return
                }
                DispatchQueue.main.async {
                    self.connectionPID = pidString
                    self.statusMessage = "正在连接..."
                    self.logs += "进程已启动，PID: \(pidString)\n正在建立连接...\n"
                    self.startLogTail(path: logPath)
                }
            }
        }
    }
    
    func disconnect() {
        self.statusMessage = "Disconnecting..."

        DispatchQueue.global(qos: .userInitiated).async {
            let result = LocalPrivilegedHelper.run(arguments: ["disconnect"])
            DispatchQueue.main.async {
                switch result {
                case .success:
                        self.isConnected = false
                        self.connectionPID = nil
                        self.statusMessage = "已断开"
                        self.logs += "已断开连接。\n"
                        self.resetRouteConfiguration()
                case .failure(let error):
                    self.logs += "断开失败: \(error.localizedDescription)\n"
                    self.statusMessage = "断开失败"
                }
            }
        }
    }
    
    func cleanupConnection() {
        guard LocalPrivilegedHelper.isInstalled else { return }
        _ = LocalPrivilegedHelper.run(arguments: ["disconnect"])
        connectionPID = nil
        isConnected = false
        resetRouteConfiguration()
    }
    
    private func startLogTail(path: String) {
        // Simple poller to read logs and detect connection status
        var pollCount = 0
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { timer in
            pollCount += 1
            
            // Stop if disconnected or no PID
            if self.isConnected == false && self.connectionPID == nil {
                timer.invalidate()
                return
            }
            
            // ppp0 appears before IPCP assigns its peer address. Wait for the
            // peer address so route setup cannot race with PPP negotiation.
            if !self.isConnected, let gateway = self.getPPPGateway() {
                self.isConnected = true
                self.statusMessage = "已连接 (PID: \(self.connectionPID ?? ""))"
                self.configureRoutes(gateway: gateway)
            }
            
            if let content = try? String(contentsOfFile: path) {
                DispatchQueue.main.async {
                    // 保留路由配置相关日志，只更新连接日志部分
                    if content.isEmpty {
                        if !self.logs.contains("正在配置路由") {
                            self.logs = "正在获取日志..."
                        }
                    } else {
                        // 保留路由配置日志
                        if self.logs.contains("路由配置") {
                            // 不覆盖，只更新状态
                        } else {
                            self.logs = content
                        }
                    }
                    
                    // Check for errors
                    let authenticationFailed = content.localizedCaseInsensitiveContains("authentication failed")
                    let connectionFailed = authenticationFailed
                        || content.contains("**Error")
                        || content.contains("Connection terminated")
                        || content.contains("Connection was aborted")
                        || content.contains("Could not forward packet to pppd")
                        || content.contains("Could not lookup host")
                    if connectionFailed {
                        if self.isConnected {
                            self.isConnected = false
                            self.statusMessage = authenticationFailed ? "账号或密码验证失败" : "连接失败"
                            self.connectionPID = nil
                            timer.invalidate()
                        } else if self.connectionPID != nil {
                            // Process started but failed before connecting
                            self.statusMessage = authenticationFailed ? "账号或密码验证失败" : "连接失败"
                            self.connectionPID = nil
                            timer.invalidate()
                        }
                    }
                }
            } else {
                // Log file doesn't exist yet or can't be read
                DispatchQueue.main.async {
                    if pollCount <= 3 {
                        self.logs = "等待连接..."
                    }
                }
            }
        }
    }
    
    // MARK: - Route Configuration
    
    private var routesConfigured = false
    
    /// 配置VPN路由，只让指定网段走VPN
    private func configureRoutes(gateway knownGateway: String? = nil) {
        guard !routesConfigured else { return }
        routesConfigured = true

        guard !pendingRoutes.isEmpty else {
            DispatchQueue.main.async {
                self.logs += "\nVPN 已连接，未配置自定义分流网段。\n"
            }
            return
        }
        
        DispatchQueue.main.async {
            self.logs += "\n正在配置路由...\n"
        }
        
        // 首先获取ppp0的网关地址（对端IP）
        guard let gateway = knownGateway ?? getPPPGateway() else {
            DispatchQueue.main.async {
                self.routesConfigured = false
                self.logs += "无法获取VPN网关地址，路由配置失败\n"
            }
            return
        }
        
        DispatchQueue.main.async {
            self.logs += "VPN 网关地址: \(gateway)\n"
        }
        
        DispatchQueue.main.async {
            self.logs += "执行路由命令...\n"
        }

        DispatchQueue.global(qos: .userInitiated).async {
            let result = LocalPrivilegedHelper.run(arguments: ["routes", gateway] + self.pendingRoutes)
            DispatchQueue.main.async {
                switch result {
                case .failure(let error):
                        self.routesConfigured = false
                        self.logs += "路由配置失败: \(error.localizedDescription)\n"
                case .success(let commandResult):
                        if !commandResult.output.isEmpty {
                            self.logs += "路由配置输出: \(commandResult.output)\n"
                        }
                        self.logs += "路由配置成功！以下网段已通过VPN路由：\n"
                        for route in self.pendingRoutes {
                            self.logs += "  • \(route) → \(gateway)\n"
                        }
                }
            }
        }
    }
    
    /// 获取ppp0接口的对端网关地址
    private func getPPPGateway() -> String? {
        let task = Process()
        let pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/sbin/ifconfig")
        task.arguments = ["ppp0"]
        task.standardOutput = pipe
        task.standardError = Pipe()

        do {
            try task.run()
            task.waitUntilExit()
            guard task.terminationStatus == 0 else { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            guard let result = String(data: data, encoding: .utf8), result.contains("-->") else { return nil }

            let parts = result.components(separatedBy: "-->")
            if parts.count >= 2 {
                let gatewayPart = parts[1].trimmingCharacters(in: .whitespaces)
                let gateway = gatewayPart.components(separatedBy: .whitespacesAndNewlines).first ?? ""
                if !gateway.isEmpty {
                    return gateway
                }
            }
        } catch {
            return nil
        }
        return nil
    }
    
    /// 清理路由配置状态
    private func resetRouteConfiguration() {
        routesConfigured = false
        pendingRoutes = []
    }

    private static func isValidIPv4CIDR(_ value: String) -> Bool {
        let parts = value.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, let prefix = Int(parts[1]), (0...32).contains(prefix) else {
            return false
        }
        let octets = parts[0].split(separator: ".", omittingEmptySubsequences: false)
        guard octets.count == 4 else { return false }
        return octets.allSatisfy { part in
            guard !part.isEmpty, part.allSatisfy(\.isNumber), let number = Int(part) else { return false }
            return (0...255).contains(number)
        }
    }
    
    // MARK: - DNS Helper
    
    private func resolveHostname(_ hostname: String) -> String? {
        let task = Process()
        task.launchPath = "/usr/bin/host"
        task.arguments = ["-t", "A", hostname]
        
        let pipe = Pipe()
        task.standardOutput = pipe
        
        do {
            try task.run()
            task.waitUntilExit()
            
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let output = String(data: data, encoding: .utf8) {
                // output format often: "hostname has address 1.2.3.4"
                if let range = output.range(of: "has address ") {
                    let ipPart = output[range.upperBound...]
                    var ip = ipPart.trimmingCharacters(in: .whitespacesAndNewlines)
                    // Take first line if multiple
                    if let firstLine = ip.components(separatedBy: .newlines).first {
                        ip = firstLine
                    }
                    return ip
                }
            }
        } catch {
            return nil
        }
        
        return nil
    }
    
    private func findSSTPClientPath() -> String? {
        Self.sstpClientPaths.first { FileManager.default.fileExists(atPath: $0) }
    }
    
    private func shellQuoted(_ value: String) -> String {
        "'\(value.replacingOccurrences(of: "'", with: "'\"'\"'"))'"
    }
    
    private func appleScriptStringLiteral(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }
    
}
