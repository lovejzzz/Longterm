//
//  ContentView.swift
//  Longterm Gym
//
//  Created by Tian Xing on 5/24/26.
//

import SwiftUI

struct ContentView: View {
    @State private var selectedTab: AppTab = .wall
    @State private var focusedWallRunId: UUID?
    @State private var isTabBarHidden = false

    var body: some View {
        ZStack {
            WallView(focusedRunId: $focusedWallRunId,
                     tabBarHidden: $isTabBarHidden)
                .opacity(selectedTab == .wall ? 1 : 0)
                .allowsHitTesting(selectedTab == .wall)
                .accessibilityHidden(selectedTab != .wall)

            BinderView(onShowWallRun: { runId in
                selectedTab = .wall
                DispatchQueue.main.async {
                    focusedWallRunId = runId
                }
            }, tabBarHidden: $isTabBarHidden)
                .opacity(selectedTab == .binder ? 1 : 0)
                .allowsHitTesting(selectedTab == .binder)
                .accessibilityHidden(selectedTab != .binder)

            SettingsView()
                .opacity(selectedTab == .settings ? 1 : 0)
                .allowsHitTesting(selectedTab == .settings)
                .accessibilityHidden(selectedTab != .settings)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !isTabBarHidden {
                SlimTabBar(selectedTab: $selectedTab)
                    .padding(.horizontal, 24)
                    .padding(.top, 4)
                    .padding(.bottom, 8)
            }
        }
        .onChange(of: selectedTab) { _, _ in
            isTabBarHidden = false
        }
    }
}

private enum AppTab: String, CaseIterable, Identifiable {
    case wall
    case binder
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wall: return "Wall"
        case .binder: return "Shelf"
        case .settings: return "Settings"
        }
    }

    var icon: String {
        switch self {
        case .wall: return "square.grid.3x3"
        case .binder: return "books.vertical"
        case .settings: return "gearshape"
        }
    }
}

private struct SlimTabBar: View {
    @Binding var selectedTab: AppTab

    var body: some View {
        HStack(spacing: 2) {
            ForEach(AppTab.allCases) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 18, weight: .semibold))
                        Text(tab.title)
                            .font(.system(size: 10, weight: .medium, design: .serif))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .foregroundStyle(selectedTab == tab ? PaperTheme.ink : PaperTheme.inkSoft)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(selectedTab == tab ? PaperTheme.wallBg.opacity(0.95) : Color.clear)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
            }
        }
        .padding(4)
        .frame(maxWidth: 286)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(PaperTheme.paper.opacity(0.96))
                .shadow(color: .black.opacity(0.14), radius: 8, x: 0, y: 3)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(PaperTheme.paperEdge, lineWidth: 0.6)
        )
    }
}
