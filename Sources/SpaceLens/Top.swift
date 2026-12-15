import SwiftUI

/// Топ крупных папок без «матрёшек»: просто 50 самых больших дали бы /Users, домашнюю папку и другие родительские.
/// Поэтому крупная папка, которая в основном состоит из подпапок, раскрывается в них — пока не наберётся нужное число.
/// Папки в списке не вложены друг в друга и вместе не пересекаются.
enum TopFolders {
    static func compute(_ root: FileNode, limit: Int = 50) -> [FileNode] {
        func dirs(_ n: FileNode) -> [FileNode] { n.children.filter { $0.isDir && !$0.isAggregate } }
        /// Раскрываем, если ≥ 60% размера — подпапки и среди них есть заметная (≥ 8%): иначе это «куча мелочи», оставляем целиком.
        func expandable(_ n: FileNode) -> Bool {
            let d = dirs(n)
            guard n.size > 0, let biggest = d.map(\.size).max() else { return false }
            return Double(d.reduce(Int64(0)) { $0 + $1.size }) >= 0.6 * Double(n.size) && Double(biggest) >= 0.08 * Double(n.size)
        }
        var frontier = dirs(root)
        var guardN = 0
        while frontier.count < limit, guardN < 2000 {
            guardN += 1
            var best = -1
            for (i, n) in frontier.enumerated() where expandable(n) && (best < 0 || n.size > frontier[best].size) { best = i }
            guard best >= 0 else { break }
            let n = frontier.remove(at: best)
            frontier.append(contentsOf: dirs(n))
        }
        return Array(frontier.sorted { $0.size > $1.size }.prefix(limit))
    }
}

struct TopFoldersView: View {
    @EnvironmentObject var app: AppState
    @State private var items: [FileNode] = []
    @State private var hover: UUID?

    private var key: String { "\(app.root?.id.uuidString ?? "")-\(app.root?.size ?? 0)" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider().opacity(0.5)
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, n in row(i + 1, n) }
                }
                .padding(10)
            }
        }
        .task(id: key) { if let r = app.root { items = TopFolders.compute(r) } }
    }

    private var header: some View {
        let root = app.root
        return HStack(spacing: 10) {
            Image(systemName: "list.number").font(.system(size: 15, weight: .semibold)).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text("Топ-\(items.count) крупных папок").font(.system(size: 14, weight: .bold, design: .rounded))
                Text("\(root?.path == "/" ? "весь диск" : (root?.name ?? "")) · \(fmtSize(root?.size ?? 0)) · папки не вложены друг в друга")
                    .font(.system(size: 11.5, design: .rounded)).foregroundStyle(.secondary)
            }
            Spacer()
            if let r = root, r.path != "/" {
                Button("Сканировать весь диск") { app.topMode = false; app.scan(URL(fileURLWithPath: "/")) }
                    .buttonStyle(PillButton()).fixedSize()
                    .help("Сейчас топ считается только внутри «\(r.name)». Чтобы увидеть весь компьютер, просканируйте диск целиком.")
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
    }

    private func row(_ rank: Int, _ n: FileNode) -> some View {
        let share = Double(n.size) / Double(max(items.first?.size ?? 1, 1))   // полоска — относительно самой крупной папки
        let verdict = Safety.shared.verdict(for: n)
        let home = NSHomeDirectory()
        let parent = n.parent?.path ?? ""
        let parentShort = parent.hasPrefix(home) ? "~" + parent.dropFirst(home.count) : parent
        return HStack(spacing: 12) {
            Text("\(rank)").font(.system(size: 11.5, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundStyle(.tertiary).frame(width: 24, alignment: .trailing)
            Image(nsImage: IconCache.icon(n.path)).resizable().frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(n.name).font(.system(size: 13, weight: .semibold, design: .rounded)).lineLimit(1)
                    if !verdict.canTrash { Image(systemName: "lock.fill").font(.system(size: 9)).foregroundStyle(.secondary) }
                    Text(parentShort).font(.system(size: 11, design: .rounded)).foregroundStyle(.tertiary).lineLimit(1).truncationMode(.head)
                }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.08))
                        Capsule().fill(app.folderColor.opacity(0.85)).frame(width: max(3, g.size.width * min(1, share)))
                    }
                }
                .frame(height: 5)
            }
            if hover == n.id {
                HStack(spacing: 6) {
                    miniButton("folder", "Показать в Finder") { app.reveal(n) }
                    miniButton("square.grid.2x2", "Показать на карте") { app.zoom(to: n) }
                    if verdict.canTrash { miniButton("trash", "В Корзину…") { app.requestTrash([n]) } }
                }
            }
            Text(fmtSize(n.size)).font(.system(size: 13, weight: .semibold, design: .rounded)).monospacedDigit().frame(width: 84, alignment: .trailing)
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(hover == n.id ? 0.07 : 0)))
        .contentShape(Rectangle())
        .onHover { hover = $0 ? n.id : (hover == n.id ? nil : hover) }
        .onTapGesture { app.zoom(to: n) }
        .help("\(n.path)\n\(fmtSize(n.size)) · \(String(format: "%.1f", Double(n.size) / Double(max(app.root?.size ?? 1, 1)) * 100))% от просканированного")
    }

    private func miniButton(_ symbol: String, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).frame(width: 26, height: 26)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.1)))
        }
        .buttonStyle(.plain).help(help)
    }
}

/// Подсветка окна, когда над ним держат папку из Finder.
struct DropHint: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.accentColor.opacity(0.12))
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(0.9), style: StrokeStyle(lineWidth: 3, dash: [10, 7]))
            VStack(spacing: 10) {
                Image(systemName: "folder.badge.plus").font(.system(size: 40, weight: .semibold))
                Text("Отпустите, чтобы открыть папку").font(.system(size: 16, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(Color.accentColor)
            .padding(28)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .padding(8)
        .allowsHitTesting(false)
    }
}
