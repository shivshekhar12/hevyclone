import SwiftUI

/// Floating rest countdown shown above the content while a rest timer runs.
/// Reads the remaining seconds straight off the coordinator (which owns the one
/// timer) and offers ±15s and skip controls.
struct RestTimerBar: View {
    @ObservedObject var coordinator: ActiveWorkoutCoordinator

    var body: some View {
        if let remaining = coordinator.restRemaining, let rest = coordinator.rest {
            HStack(spacing: 14) {
                Button { coordinator.adjustRest(by: -15) } label: {
                    Label("-15", systemImage: "minus")
                        .labelStyle(.titleOnly)
                }

                VStack(spacing: 2) {
                    Text("Rest")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.8))
                    Text(Format.clock(remaining))
                        .font(.title3.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.white)
                }
                .frame(maxWidth: .infinity)
                .overlay(alignment: .bottom) {
                    ProgressView(value: progress(rest: rest, remaining: remaining))
                        .tint(.white)
                        .offset(y: 10)
                }

                Button { coordinator.adjustRest(by: 15) } label: {
                    Label("+15", systemImage: "plus")
                        .labelStyle(.titleOnly)
                }

                Button { coordinator.skipRest() } label: {
                    Image(systemName: "xmark.circle.fill")
                }
            }
            .font(.callout.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(Color.accentColor, in: Capsule())
            .padding(.horizontal)
            .shadow(radius: 6, y: 3)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func progress(rest: RestTimerState, remaining: Int) -> Double {
        guard rest.total > 0 else { return 0 }
        return Double(rest.total - remaining) / Double(rest.total)
    }
}
