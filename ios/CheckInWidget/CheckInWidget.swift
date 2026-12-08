import SwiftUI
import WidgetKit

private let appGroupIdentifier = "group.com.checkintrack.app"
private let snapshotStorageKey = "checkin_widget_snapshot"

struct WidgetTaskPayload: Codable, Hashable {
    let title: String
    let rating: Int
    let isCompleted: Bool
}

struct WidgetSnapshotPayload: Codable {
    let weekStartIso: String
    let weekLabel: String
    let ownerName: String
    let averageRating: Double
    let focusTitle: String
    let focusRating: Int
    let focusCompleted: Bool
    let completedTaskCount: Int
    let totalTaskCount: Int
    let tasks: [WidgetTaskPayload]

    static let placeholder = WidgetSnapshotPayload(
        weekStartIso: "2026-12-07",
        weekLabel: "Dec 7 – Dec 13",
        ownerName: "Alex",
        averageRating: 8.0,
        focusTitle: "Be fully present during evening wind-down",
        focusRating: 8,
        focusCompleted: true,
        completedTaskCount: 2,
        totalTaskCount: 3,
        tasks: [
            WidgetTaskPayload(title: "Renew car registration", rating: 10, isCompleted: true),
            WidgetTaskPayload(title: "Clean out winter coat closet", rating: 7, isCompleted: true),
            WidgetTaskPayload(title: "Draft travel budget sheet", rating: 4, isCompleted: false),
        ]
    )
}

struct CheckInTimelineEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshotPayload?
}

struct CheckInTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> CheckInTimelineEntry {
        CheckInTimelineEntry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (CheckInTimelineEntry) -> Void) {
        if context.isPreview {
            completion(CheckInTimelineEntry(date: Date(), snapshot: .placeholder))
            return
        }
        completion(CheckInTimelineEntry(date: Date(), snapshot: loadSnapshot()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CheckInTimelineEntry>) -> Void) {
        let now = Date()
        let entry = CheckInTimelineEntry(date: now, snapshot: loadSnapshot())
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
            ?? now.addingTimeInterval(86400)
        completion(Timeline(entries: [entry], policy: .after(tomorrow)))
    }

    private func loadSnapshot() -> WidgetSnapshotPayload? {
        guard
            let defaults = UserDefaults(suiteName: appGroupIdentifier),
            let rawJson = defaults.string(forKey: snapshotStorageKey),
            let data = rawJson.data(using: .utf8)
        else {
            return nil
        }
        return try? JSONDecoder().decode(WidgetSnapshotPayload.self, from: data)
    }
}

struct CheckInWidgetEntryView: View {
    var entry: CheckInTimelineProvider.Entry
    @Environment(\.widgetFamily) var family

    private var accentGreen: Color {
        Color(red: 0.247, green: 0.431, blue: 0.345)
    }

    var body: some View {
        if let snap = entry.snapshot {
            let isCompact = family == .systemMedium
            VStack(alignment: .leading, spacing: isCompact ? 6 : 10) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("MY WEEKLY COMMITMENTS")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(accentGreen)
                        Text("\(snap.weekLabel) • \(snap.ownerName)")
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                    }
                    Spacer()
                    Text(String(format: "%.1f/10", snap.averageRating))
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(accentGreen.opacity(0.15))
                        .foregroundColor(accentGreen)
                        .clipShape(Capsule())
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("WEEKLY FOCUS")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(accentGreen)
                        Spacer()
                        Text("\(snap.focusCompleted ? "✓ " : "")\(snap.focusRating)/10")
                            .font(.system(size: 11, weight: .bold))
                    }
                    Text(snap.focusTitle.isEmpty ? "No weekly focus set yet" : snap.focusTitle)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(isCompact ? 1 : 2)
                        .privacySensitive()
                    ProgressView(value: Double(min(max(snap.focusRating, 0), 10)), total: 10.0)
                        .tint(accentGreen)
                }
                .padding(isCompact ? 7 : 10)
                .background(Color.secondary.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

                if family == .systemLarge {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("MY TASKS")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("\(snap.completedTaskCount)/\(snap.totalTaskCount) completed")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        if snap.tasks.isEmpty {
                            Text("Add weekly tasks in Check-In to track them here.")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        } else {
                            let visibleTasks = Array(snap.tasks.prefix(3))
                            ForEach(Array(visibleTasks.enumerated()), id: \.offset) { _, task in
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text("\(task.isCompleted ? "✓" : "○") \(task.title)")
                                            .font(.system(size: 12, weight: .medium))
                                            .lineLimit(1)
                                            .privacySensitive()
                                        Spacer()
                                        Text("\(task.rating)/10")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundColor(.secondary)
                                    }
                                    ProgressView(
                                        value: Double(min(max(task.rating, 0), 10)),
                                        total: 10.0
                                    )
                                    .tint(accentGreen)
                                }
                            }
                            if snap.tasks.count > 3 {
                                Text("+\(snap.tasks.count - 3) more in Check-In")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(10)
                    .background(Color.secondary.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                } else {
                    Text("Tasks: \(snap.completedTaskCount)/\(snap.totalTaskCount) completed")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("MY WEEKLY COMMITMENTS")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(accentGreen)
                Text("Open Weekly Check-In to log your Focus and Tasks for this week.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.secondary)
            }
        }
    }
}

@main
struct CheckInWidget: Widget {
    let kind: String = "CheckInWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CheckInTimelineProvider()) { entry in
            if #available(iOSApplicationExtension 17.0, *) {
                CheckInWidgetEntryView(entry: entry)
                    .containerBackground(.fill.tertiary, for: .widget)
            } else {
                CheckInWidgetEntryView(entry: entry)
                    .padding()
            }
        }
        .configurationDisplayName("My Weekly Focus & Tasks")
        .description("Track your current weekly focus, tasks, and 0–10 completion ratings.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}
