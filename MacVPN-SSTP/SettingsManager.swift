//
//  SettingsManager.swift
//  MacVPN-SSTP
//
//  Created by even on 2025/12/27.
//

import Foundation
import Security

/// 管理VPN设置的持久化存储
class SettingsManager {
    static let shared = SettingsManager()
    
    private let serverKey = "vpn_server_address"
    private let routesKey = "vpn_split_routes"
    private let usernameKey = "vpn_username"
    private let rememberPasswordKey = "vpn_remember_password"
    private let keychainService = "com.macvpn.sstp"
    private let keychainAccount = "vpn_password"
    
    private init() {}
    
    // MARK: - UserDefaults Storage
    
    /// 保存服务器地址
    func saveServer(_ server: String) {
        UserDefaults.standard.set(server, forKey: serverKey)
    }
    
    /// 获取保存的服务器地址
    func getServer() -> String {
        return UserDefaults.standard.string(forKey: serverKey) ?? ""
    }

    func saveRoutes(_ routes: String) {
        UserDefaults.standard.set(routes, forKey: routesKey)
    }

    func getRoutes() -> String {
        UserDefaults.standard.string(forKey: routesKey) ?? ""
    }
    
    /// 保存用户名
    func saveUsername(_ username: String) {
        UserDefaults.standard.set(normalizeUsername(username), forKey: usernameKey)
    }
    
    /// 获取保存的用户名
    func getUsername() -> String {
        let storedUsername = UserDefaults.standard.string(forKey: usernameKey) ?? ""
        let normalizedUsername = normalizeUsername(storedUsername)
        if normalizedUsername != storedUsername {
            UserDefaults.standard.set(normalizedUsername, forKey: usernameKey)
        }
        return normalizedUsername
    }

    private func normalizeUsername(_ username: String) -> String {
        var result = username
        while result.contains("\\\\") {
            result = result.replacingOccurrences(of: "\\\\", with: "\\")
        }
        return result
    }
    
    /// 保存"记住密码"选项状态
    func saveRememberPassword(_ remember: Bool) {
        UserDefaults.standard.set(remember, forKey: rememberPasswordKey)
    }
    
    /// 获取"记住密码"选项状态
    func getRememberPassword() -> Bool {
        return UserDefaults.standard.bool(forKey: rememberPasswordKey)
    }
    
    // MARK: - Keychain Storage (for password)
    
    /// 将密码安全地保存到Keychain
    func savePasswordToKeychain(_ password: String) -> Bool {
        guard !password.isEmpty else {
            // 如果密码为空，删除已保存的密码
            deletePasswordFromKeychain()
            return true
        }
        
        // 先删除旧密码
        deletePasswordFromKeychain()
        
        let passwordData = password.data(using: .utf8)!
        
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecValueData as String: passwordData
        ]
        
        let status = SecItemAdd(query as CFDictionary, nil)
        return status == errSecSuccess
    }
    
    /// 从Keychain读取密码
    func getPasswordFromKeychain() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        
        var dataTypeRef: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &dataTypeRef)
        
        if status == errSecSuccess, let data = dataTypeRef as? Data {
            return String(data: data, encoding: .utf8)
        }
        
        return nil
    }
    
    /// 从Keychain删除密码
    @discardableResult
    func deletePasswordFromKeychain() -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
    
    // MARK: - Convenience Methods
    
    /// 保存所有VPN连接设置
    func saveAllSettings(server: String, routes: String, username: String, password: String, rememberPassword: Bool) {
        saveServer(server)
        saveRoutes(routes)
        saveUsername(username)
        saveRememberPassword(rememberPassword)
        
        if rememberPassword {
            _ = savePasswordToKeychain(password)
        } else {
            deletePasswordFromKeychain()
        }
    }
    
    /// 加载所有VPN连接设置
    func loadAllSettings() -> (server: String, routes: String, username: String, password: String, rememberPassword: Bool) {
        let server = getServer()
        let routes = getRoutes()
        let username = getUsername()
        let rememberPassword = getRememberPassword()
        let password = rememberPassword ? (getPasswordFromKeychain() ?? "") : ""
        
        return (server, routes, username, password, rememberPassword)
    }
}
