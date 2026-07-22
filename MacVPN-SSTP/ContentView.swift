//
//  ContentView.swift
//  MacVPN-SSTP
//
//  Created by even on 2025/11/28.
//

import SwiftUI

struct ContentView: View {
    @StateObject private var sstpManager = SSTPManager.shared
    
    @State private var server = ""
    @State private var routes = ""
    @State private var username = ""
    @State private var password = ""
    @State private var isPasswordVisible = false
    @State private var showLogs = false
    @State private var rememberPassword = false
    
    private let settingsManager = SettingsManager.shared
    
    private var trimmedServer: String {
        server.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    private var trimmedUsername: String {
        username.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    private var canConnect: Bool {
        sstpManager.dependenciesInstalled
            && sstpManager.privilegedHelperInstalled
            && !trimmedServer.isEmpty
            && !trimmedUsername.isEmpty
            && !password.isEmpty
    }

    private var canUseConnectionButton: Bool {
        sstpManager.isConnected || canConnect
    }
    
    var body: some View {
        ZStack {
            // 渐变背景
            LinearGradient(
                gradient: Gradient(colors: [
                    Color(red: 0.1, green: 0.2, blue: 0.45),
                    Color(red: 0.2, green: 0.3, blue: 0.6)
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            
            VStack(spacing: 0) {
                // 顶部标题区域
                VStack(spacing: 8) {
                    HStack(spacing: 12) {
                        // VPN图标
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 32))
                            .foregroundColor(.white)
                        
                        Text("MacVPN")
                            .font(.system(size: 36, weight: .bold))
                            .foregroundColor(.white)
                    }
                    
                    Text("SSTP Protocol")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white.opacity(0.8))
                }
                .padding(.top, 30)
                .padding(.bottom, 20)
                
                // 连接状态指示器
                HStack(spacing: 12) {
                    Circle()
                        .fill(sstpManager.isConnected ? Color.green : Color.gray.opacity(0.5))
                        .frame(width: 12, height: 12)
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.3), lineWidth: 2)
                        )
                        .shadow(color: sstpManager.isConnected ? .green.opacity(0.6) : .clear, radius: 8)
                    
                    Text(sstpManager.statusMessage)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.white)
                }
                .padding(.vertical, 12)
                .padding(.horizontal, 24)
                .background(
                    RoundedRectangle(cornerRadius: 20)
                        .fill(Color.white.opacity(0.15))
                        .overlay(
                            RoundedRectangle(cornerRadius: 20)
                                .stroke(Color.white.opacity(0.2), lineWidth: 1)
                        )
                )
                .padding(.bottom, 25)
                
                // 主内容区域
                ScrollView {
                    VStack(spacing: 20) {
                        // 依赖检测卡片
                        if !sstpManager.dependenciesInstalled {
                            VStack(alignment: .leading, spacing: 16) {
                                HStack(spacing: 10) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundColor(.orange)
                                        .font(.system(size: 20))
                                    
                                    Text("依赖检测")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundColor(.primary)
                                }
                                
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack {
                                        Image(systemName: sstpManager.homebrewInstalled ? "checkmark.circle.fill" : "xmark.circle.fill")
                                            .foregroundColor(sstpManager.homebrewInstalled ? .green : .red)
                                        Text("Homebrew")
                                            .font(.system(size: 14))
                                        Spacer()
                                        Text(sstpManager.homebrewInstalled ? "已安装" : "未安装")
                                            .font(.system(size: 12))
                                            .foregroundColor(.secondary)
                                    }
                                    
                                    HStack {
                                        Image(systemName: sstpManager.sstpClientInstalled ? "checkmark.circle.fill" : "xmark.circle.fill")
                                            .foregroundColor(sstpManager.sstpClientInstalled ? .green : .red)
                                        Text("SSTP 客户端")
                                            .font(.system(size: 14))
                                        Spacer()
                                        Text(sstpManager.sstpClientInstalled ? "已安装" : "未安装")
                                            .font(.system(size: 12))
                                            .foregroundColor(.secondary)
                                    }
                                }
                                .padding(.vertical, 8)
                                
                                if sstpManager.isInstallingDependencies {
                                    HStack {
                                        ProgressView()
                                            .scaleEffect(0.8)
                                        Text("正在安装...")
                                            .font(.system(size: 14))
                                            .foregroundColor(.secondary)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                } else {
                                    Button(action: {
                                        sstpManager.installDependencies()
                                    }) {
                                        HStack(spacing: 8) {
                                            Image(systemName: "arrow.down.circle.fill")
                                                .font(.system(size: 16))
                                            Text("一键安装依赖")
                                                .font(.system(size: 14, weight: .semibold))
                                        }
                                        .foregroundColor(.white)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(
                                            LinearGradient(
                                                gradient: Gradient(colors: [Color.orange.opacity(0.8), Color.orange]),
                                                startPoint: .leading,
                                                endPoint: .trailing
                                            )
                                        )
                                        .cornerRadius(10)
                                    }
                                    .buttonStyle(PlainButtonStyle())
                                }
                                
                                Text("💡 提示：安装过程需要输入Mac电脑密码以获取管理员权限")
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                                    .padding(.top, 4)
                            }
                            .padding(20)
                            .background(
                                RoundedRectangle(cornerRadius: 16)
                                    .fill(Color.orange.opacity(0.05))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16)
                                            .stroke(Color.orange.opacity(0.3), lineWidth: 2)
                                    )
                                    .shadow(color: .orange.opacity(0.1), radius: 10, x: 0, y: 4)
                            )
                        }

                        if sstpManager.dependenciesInstalled && !sstpManager.privilegedHelperInstalled {
                            VStack(alignment: .leading, spacing: 14) {
                                HStack(spacing: 10) {
                                    Image(systemName: "lock.shield.fill")
                                        .foregroundColor(.blue)
                                        .font(.system(size: 20))
                                    Text("启用免密码连接")
                                        .font(.system(size: 16, weight: .semibold))
                                }

                                Text("首次启用需要输入一次 Mac 管理员密码。之后连接、配置路由和断开连接都不会再次询问，本机密码不会被 App 保存。")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)

                                Button(action: {
                                    sstpManager.installPrivilegedHelper()
                                }) {
                                    HStack(spacing: 8) {
                                        if sstpManager.isInstallingPrivilegedHelper {
                                            ProgressView()
                                                .controlSize(.small)
                                        } else {
                                            Image(systemName: "checkmark.shield.fill")
                                        }
                                        Text(sstpManager.isInstallingPrivilegedHelper ? "正在启用..." : "启用免密码连接")
                                            .font(.system(size: 14, weight: .semibold))
                                    }
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(Color.blue)
                                    .cornerRadius(8)
                                }
                                .buttonStyle(PlainButtonStyle())
                                .disabled(sstpManager.isInstallingPrivilegedHelper)
                            }
                            .padding(20)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(Color.blue.opacity(0.06))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8)
                                            .stroke(Color.blue.opacity(0.3), lineWidth: 1)
                                    )
                            )
                        }
                        
                        // 连接信息卡片
                        VStack(alignment: .leading, spacing: 18) {
                            Text("连接配置")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.primary)
                            
                            VStack(spacing: 14) {
                                // 服务器地址
                                VStack(alignment: .leading, spacing: 6) {
                                    Label("服务器地址", systemImage: "server.rack")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(.secondary)
                                    
                                    TextField("vpn.example.com", text: $server)
                                        .textFieldStyle(ModernTextFieldStyle())
                                }

                                VStack(alignment: .leading, spacing: 6) {
                                    Label("分流网段（可选）", systemImage: "arrow.triangle.branch")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(.secondary)

                                    TextField("例如：10.0.0.0/8, 192.168.1.0/24", text: $routes)
                                        .textFieldStyle(ModernTextFieldStyle())

                                    Text("多个 IPv4 CIDR 可用逗号、空格或换行分隔；留空则不添加自定义路由")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }
                                
                                // 用户名
                                VStack(alignment: .leading, spacing: 6) {
                                    Label("用户名", systemImage: "person.fill")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(.secondary)
                                    
                                    TextField("请输入用户名", text: $username)
                                        .textFieldStyle(ModernTextFieldStyle())
                                }
                                
                                // 密码
                                VStack(alignment: .leading, spacing: 6) {
                                    Label("密码", systemImage: "key.fill")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(.secondary)
                                    
                                    HStack(spacing: 0) {
                                        RomanPasswordField(
                                            text: $password,
                                            isSecure: !isPasswordVisible
                                        )
                                        .id(isPasswordVisible)
                                        .padding(.leading, 10)
                                        .frame(height: 34)

                                        Button {
                                            isPasswordVisible.toggle()
                                        } label: {
                                            Image(systemName: isPasswordVisible ? "eye.slash" : "eye")
                                                .foregroundStyle(.secondary)
                                                .frame(width: 34, height: 34)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .help(isPasswordVisible ? "隐藏密码" : "显示密码")
                                        .accessibilityLabel(isPasswordVisible ? "隐藏密码" : "显示密码")
                                    }
                                    .background(
                                        RoundedRectangle(cornerRadius: 8)
                                            .fill(Color(NSColor.controlBackgroundColor))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 8)
                                                    .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                                            )
                                    )

                                    Text("自动使用英文输入，仅支持半角字符")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }
                                
                                // 记住密码开关
                                Toggle(isOn: $rememberPassword) {
                                    HStack(spacing: 6) {
                                        Image(systemName: "lock.shield")
                                            .font(.system(size: 12))
                                        Text("记住密码")
                                            .font(.system(size: 13))
                                    }
                                    .foregroundColor(.secondary)
                                }
                                .toggleStyle(SwitchToggleStyle(tint: .blue))
                                .padding(.top, 4)
                            }
                        }
                        .padding(24)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color(NSColor.windowBackgroundColor))
                                .shadow(color: .black.opacity(0.1), radius: 10, x: 0, y: 4)
                        )
                        
                        // 连接按钮
                        Button(action: {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                if sstpManager.isConnected {
                                    sstpManager.disconnect()
                                } else {
                                    // 保存设置
                                    settingsManager.saveAllSettings(
                                        server: trimmedServer,
                                        routes: routes,
                                        username: trimmedUsername,
                                        password: password,
                                        rememberPassword: rememberPassword
                                    )
                                    sstpManager.connect(
                                        server: trimmedServer,
                                        user: trimmedUsername,
                                        pass: password,
                                        routes: routes
                                    )
                                }
                            }
                        }) {
                            HStack(spacing: 12) {
                                Image(systemName: sstpManager.isConnected ? "stop.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 20))
                                
                                Text(sstpManager.isConnected ? "断开连接" : "连接")
                                    .font(.system(size: 16, weight: .semibold))
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(
                                LinearGradient(
                                    gradient: Gradient(colors: sstpManager.isConnected ? 
                                        [Color.red.opacity(0.8), Color.red] : 
                                        [Color.blue.opacity(0.8), Color.blue]),
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .cornerRadius(12)
                            .shadow(color: (sstpManager.isConnected ? Color.red : Color.blue).opacity(0.3), 
                                    radius: 8, x: 0, y: 4)
                        }
                        .buttonStyle(PlainButtonStyle())
                        .disabled(!canUseConnectionButton)
                        .opacity(canUseConnectionButton ? 1.0 : 0.5)
                        
                        // 日志区域
                        VStack(alignment: .leading, spacing: 12) {
                            Button(action: {
                                withAnimation {
                                    showLogs.toggle()
                                }
                            }) {
                                HStack {
                                    Label("连接日志", systemImage: "clock.arrow.circlepath")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundColor(.primary)
                                    
                                    Spacer()
                                    
                                    Image(systemName: showLogs ? "chevron.up.circle.fill" : "chevron.down.circle.fill")
                                        .foregroundColor(.secondary)
                                        .imageScale(.large)
                                }
                            }
                            .buttonStyle(PlainButtonStyle())
                            
                            if showLogs {
                                ScrollView {
                                    Text(sstpManager.logs.isEmpty ? "暂无日志信息" : sstpManager.logs)
                                        .font(.system(.body, design: .monospaced))
                                        .foregroundColor(sstpManager.logs.isEmpty ? .secondary : .primary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(12)
                                }
                                .frame(height: 180)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(Color(NSColor.textBackgroundColor))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8)
                                                .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                                        )
                                )
                                .transition(.opacity.combined(with: .scale))
                            }
                        }
                        .padding(24)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color(NSColor.windowBackgroundColor))
                                .shadow(color: .black.opacity(0.1), radius: 10, x: 0, y: 4)
                        )
                    }
                    .padding(.horizontal, 30)
                    .padding(.bottom, 30)
                }
            }
        }
        .frame(minWidth: 550, minHeight: 680)
        .onAppear {
            // 加载保存的设置
            let settings = settingsManager.loadAllSettings()
            server = settings.server
            routes = settings.routes
            username = settings.username
            password = settings.password
            rememberPassword = settings.rememberPassword
            
            // 匹配预设服务器
        }
    }
}

// 现代化文本框样式
struct ModernTextFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(NSColor.controlBackgroundColor))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                    )
            )
    }
}

#Preview {
    ContentView()
}
