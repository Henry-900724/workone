//
//  ContentView.swift
//  workone
//
//  Created by 莊育霖 on 11/16/25.
//

import SwiftUI

struct ContentView: View {
    private let gridSize = 3
    private let gameDuration: Int = 30
    private let moleVisibleDuration: ClosedRange<Double> = 0.6...1.2
    private let spawnInterval: ClosedRange<Double> = 0.4...0.9

    @State private var holes: [Hole] = []
    @State private var isPlaying = false
    @State private var timeLeft: Int = 30
    @State private var score: Int = 0
    @State private var gameTask: Task<Void, Never>?

    struct Hole: Identifiable, Equatable {
        let id: Int
        var hasMole: Bool = false
        var lastAppearAt: Date? = nil
    }

    var body: some View {
        ZStack {
            AssetBackgroundView() // 從 Assets 載入名為 "background" 的圖片

            VStack(spacing: 16) {
                Text("打地鼠")
                    .font(.largeTitle.bold())

                HStack(spacing: 24) {
                    Label("時間：\(timeLeft)s", systemImage: "timer")
                    Label("分數：\(score)", systemImage: "star.fill")
                }
                .font(.title3)

                gridView
                    .padding(.horizontal)

                HStack(spacing: 16) {
                    Button(isPlaying ? "遊戲中..." : "開始遊戲") {
                        startGame()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isPlaying)

                    Button("重新開始") {
                        resetGame()
                        startGame()
                    }
                    .buttonStyle(.bordered)
                }

                if !isPlaying && timeLeft == 0 {
                    Text("時間到！你的分數：\(score)")
                        .font(.title3)
                        .padding(.top, 8)
                }

                Spacer(minLength: 12)
            }
            .padding()
        }
        .onAppear {
            setupHoles()
        }
        .onDisappear {
            gameTask?.cancel()
        }
    }

    private var gridView: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: gridSize)
        return LazyVGrid(columns: columns, spacing: 12) {
            ForEach(holes) { hole in
                HoleView(hasMole: hole.hasMole, moleImageName: "upper five") {
                    tap(on: hole.id)
                }
                .aspectRatio(1, contentMode: .fit)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: holes)
    }

    private func setupHoles() {
        holes = (0..<(gridSize * gridSize)).map { Hole(id: $0) }
        timeLeft = gameDuration
        score = 0
    }

    private func resetGame() {
        gameTask?.cancel()
        isPlaying = false
        timeLeft = gameDuration
        score = 0
        for i in holes.indices {
            holes[i].hasMole = false
            holes[i].lastAppearAt = nil
        }
    }

    private func startGame() {
        guard !isPlaying else { return }
        isPlaying = true
        timeLeft = gameDuration
        score = 0

        gameTask?.cancel()
        gameTask = Task {
            async let timerTask: Void = countdownTimer()
            async let spawnTask: Void = spawnLoop()

            _ = await (timerTask, spawnTask)

            await MainActor.run {
                isPlaying = false
                // 清空地鼠
                for i in holes.indices {
                    holes[i].hasMole = false
                }
            }
        }
    }

    private func countdownTimer() async {
        var remaining = gameDuration
        while remaining > 0 && !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            remaining -= 1
            await MainActor.run {
                timeLeft = remaining
            }
        }
    }

    private func spawnLoop() async {
        while await isGamePlaying() && !Task.isCancelled {
            // 隨機等待下一次出現
            let wait = Double.random(in: spawnInterval)
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))

            if Task.isCancelled { break }
            if await isTimeUp() { break }

            // 隨機選一個洞口生成地鼠
            await MainActor.run {
                if let idx = holes.indices.randomElement() {
                    holes[idx].hasMole = true
                    holes[idx].lastAppearAt = Date()
                    // 排程隱藏
                    scheduleHide(for: idx)
                }
            }
        }
    }

    @MainActor
    private func scheduleHide(for index: Int) {
        let visible = Double.random(in: moleVisibleDuration)
        Task { [index] in
            try? await Task.sleep(nanoseconds: UInt64(visible * 1_000_000_000))
            if Task.isCancelled { return }
            // 若還在顯示且遊戲還在進行，則隱藏
            if index < holes.count, isPlaying {
                holes[index].hasMole = false
            }
        }
    }

    private func tap(on id: Int) {
        guard isPlaying else { return }
        guard let idx = holes.firstIndex(where: { $0.id == id }) else { return }
        if holes[idx].hasMole {
            holes[idx].hasMole = false
            score += 1
        } else {
            // 你也可以選擇扣分
            // score = max(0, score - 1)
        }
    }

    @MainActor
    private func isGamePlaying() -> Bool {
        isPlaying
    }

    @MainActor
    private func isTimeUp() -> Bool {
        timeLeft <= 0
    }
}

private struct HoleView: View {
    var hasMole: Bool
    var moleImageName: String
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.brown.opacity(0.25))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(.brown.opacity(0.4), lineWidth: 2)
                    )

                if hasMole {
                    VStack(spacing: 6) {
                        Image(moleImageName)
                            .resizable()
                            .scaledToFit()
                            .padding(6)
                            .shadow(radius: 3)
                            .transition(.scale.combined(with: .opacity))

                        Text("打我！")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Image(systemName: "circle")
                        .font(.system(size: 8))
                        .foregroundStyle(.brown.opacity(0.5))
                        .transition(.opacity)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct AssetBackgroundView: View {
    var body: some View {
        GeometryReader { proxy in
            Image("background")
                .resizable()
                .scaledToFill()
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()
                .ignoresSafeArea()
        }
        .allowsHitTesting(false) // 背景不攔截點擊
    }
}

#Preview {
    ContentView()
}
