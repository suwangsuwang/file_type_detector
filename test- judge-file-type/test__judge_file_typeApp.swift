//
//  test__judge_file_typeApp.swift
//  test- judge-file-type
//
//  Created by wang su on 2025/8/22.
//

import SwiftUI
import AppKit

@main
struct test__judge_file_typeApp: App {
    init() {
        // 请求辅助功能权限（用于全局事件监听）
        requestAccessibilityPermissions()
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowStyle(.titleBar)
        .windowResizability(.contentSize)
    }
    
    private func requestAccessibilityPermissions() {
        // 检查是否有辅助功能权限
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true]
        let accessEnabled = AXIsProcessTrustedWithOptions(options as CFDictionary)
        
        if !accessEnabled {
            print("需要辅助功能权限来监听全局拖拽事件")
        }
    }
}
