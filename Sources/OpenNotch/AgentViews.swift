import SwiftUI
import NotchCore

struct AgentsView: View {
    @ObservedObject var service: AgentService
    @ObservedObject var store: Store
    var body: some View {
        // First run with no agent history: explain and offer to connect.
        if !service.anyConnected && service.sessions.isEmpty && service.recent.isEmpty {
            ConnectState(symbol: "laptopcomputer", title: "No coding agent connected",
                         detail: "Connect Claude Code or Codex to see live sessions and approve tool calls here.",
                         action: "Connect Claude Code", error: service.error) { service.setConnected(.claude, true) }
                .onAppear { if !store.isPreview { service.loadRecent() } }
        } else if let question = service.questions.first, service.permissions.isEmpty {
            QuestionCard(question: question, count: service.questions.count, service: service).padding(.horizontal, 12)
        } else if !service.permissions.isEmpty {
            HStack(alignment: .top, spacing: 16) {
                ScrollView { VStack(spacing: 4) { ForEach(service.sessions) { AgentRow(session: $0, now: store.now) } } }.frame(maxWidth: .infinity)
                Divider().opacity(0.3)
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(service.permissions.prefix(1)) { PermissionCard(permission: $0, service: service) }
                    if service.permissions.count > 1 { Text("+\(service.permissions.count - 1) more waiting").font(.system(size: 10)).foregroundStyle(.secondary) }
                }.frame(width: 320)
            }.padding(.horizontal, 12)
        } else {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 6) {
                    UsageLimitsCard(service: service, now: store.now)
                    HStack(spacing: 8) {
                        ForEach(service.visibleAgents) { agent in connectionChip(agent) }
                        Spacer()
                    }
                    HStack(spacing: 8) {
                        ForEach(service.visibleAgents) { agent in launchButton(agent) }
                    }
                    ForEach(service.sessions) { AgentRow(session: $0, now: store.now) }
                    if !service.recent.isEmpty {
                        Text("Resume in Terminal").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary).padding(.top, 2)
                        ForEach(service.recent) { session in
                            Button { service.launch(session.agent, in: session.directory, resume: session.id) } label: {
                                HStack(spacing: 8) {
                                    AgentBadge(agent: session.agent)
                                    Text(session.project).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                                    if let branch = session.branch {
                                        Text(branch).font(.system(size: 10, weight: .semibold)).foregroundStyle(.orange).lineLimit(1)
                                            .padding(.horizontal, 6).padding(.vertical, 1).background(.orange.opacity(0.18), in: Capsule())
                                    }
                                    Spacer()
                                    Text(session.modified, format: .relative(presentation: .numeric, unitsStyle: .abbreviated)).font(.system(size: 10)).foregroundStyle(.tertiary)
                                }.padding(.vertical, 3).contentShape(Rectangle())
                            }.buttonStyle(.pressable).help("\(session.agent.resumeCommand(session.id)) in \(session.directory)")
                        }
                    }
                }.padding(.horizontal, 12)
            }.onAppear { if !store.isPreview { service.loadRecent(); service.loadCodexUsage(); service.loadClaudeWebUsage() } }
        }
    }
    /// "Claude Code ●" / "Codex · Connect" status chip.
    private func connectionChip(_ agent: AgentKind) -> some View {
        let connected = service.isConnected(agent)
        return HStack(spacing: 6) {
            Circle().fill(connected ? (service.listening ? Color.green : .orange) : Color.white.opacity(0.25)).frame(width: 6, height: 6)
            Text(agent.title).font(.system(size: 11, weight: .semibold))
            if !connected {
                Button { service.setConnected(agent, true) } label: { Text("Connect").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.accent) }
                    .buttonStyle(.pressable)
                    .help(agent == .codex ? "Adds OpenNotch hooks to ~/.codex/hooks.json; review them once with /hooks in Codex" : loc("Adds OpenNotch hooks to %@", agent.hooksPath))
            }
        }.padding(.horizontal, 10).padding(.vertical, 4).background(.white.opacity(0.06), in: Capsule())
    }
    /// Open in the desktop app when that's the setting and the app is installed; otherwise Terminal.
    private func opensApp(_ agent: AgentKind) -> Bool { (store.state.preferences.agentOpenInApp ?? true) && AgentService.appInstalled(agent) }
    private func launchButton(_ agent: AgentKind) -> some View {
        Button { service.launch(agent, inApp: opensApp(agent)) } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 11, weight: .bold)).foregroundStyle(.black)
                    .frame(width: 20, height: 20).background(Color.white, in: Circle())
                VStack(alignment: .leading, spacing: 0) {
                    Text(loc("New %@ session", agent.title)).font(.system(size: 12, weight: .semibold))
                    Text(opensApp(agent) ? loc("in the %@ app", agent.appName) : service.recent.first.map { loc("in %@", $0.project) } ?? loc("in your home folder"))
                        .font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }.padding(8).frame(maxWidth: .infinity).themeTile().contentShape(Rectangle())
        }.buttonStyle(.pressable).help(opensApp(agent) ? "Opens the \(agent.appName) app" : "Opens Terminal and runs \(agent.launchCommand)")
    }
}

/// 5-hour and weekly plan usage, pinned above the sessions. Only agents that record their limits locally get
/// bars (Codex always, Claude Code once its status line is switched on); otherwise it says why there is nothing to show.
struct UsageLimitsCard: View {
    @ObservedObject var service: AgentService
    var now: Date
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Usage limits").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            ForEach(service.visibleAgents.filter { $0 != .cursor }) { agent in row(agent) }
        }.padding(8).frame(maxWidth: .infinity, alignment: .leading).themeTile()
    }
    @ViewBuilder private func row(_ agent: AgentKind) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 9) {
                AgentBadge(agent: agent).padding(.top, 2)
                if let usage = agent == .codex ? service.codexUsage : service.claudeShownUsage {
                    meters(usage)
                } else {
                    Text(message(agent)).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(3)
                    Spacer(minLength: 0)
                }
            }
            if agent == .claude { claudeActions }
        }
    }
    private func message(_ agent: AgentKind) -> String {
        if agent == .codex { return loc("No usage reported yet. Run a Codex session.") }
        if let status = service.claudeWebStatus { return status }
        if service.claudeWebConnected { return loc("Loading your claude.ai usage…") }
        if service.claudeLimitsOn { return loc("Waiting for Claude Code's next reply in a terminal. Limits show for Pro and Max plans.") }
        return loc("See your Claude limits like the Claude app does: connect claude.ai.")
    }
    /// Connect or disconnect claude.ai, and the terminal-only status line route.
    private var claudeActions: some View {
        HStack(spacing: 12) {
            if service.claudeWebConnected {
                Button { service.disconnectClaudeWeb() } label: { Text("Disconnect").font(.system(size: 11)).foregroundStyle(.secondary) }.buttonStyle(.pressable)
            } else {
                Button { service.connectClaudeWeb() } label: { Text("Connect claude.ai").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.accent) }.buttonStyle(.pressable)
                    .help(loc("Reads your usage page on claude.ai. Opt-in; your session cookie stays in your Keychain."))
            }
            if service.claudeLimitsOn {
                Button { service.setClaudeLimits(false) } label: { Text("Turn off").font(.system(size: 11)).foregroundStyle(.secondary) }.buttonStyle(.pressable)
            } else if !service.claudeWebConnected {
                Button { service.setClaudeLimits(true) } label: { Text("Show limits").font(.system(size: 11)).foregroundStyle(.secondary) }
                    .buttonStyle(.pressable).help(loc("Adds OpenNotch as the status line in %@. Your own status line keeps working.", AgentKind.claude.hooksPath))
            }
            Spacer(minLength: 0)
        }.padding(.leading, 29)
    }
    private func meters(_ usage: AgentUsage) -> some View {
        var items: [(String, UsageWindow?, String?)] = [(loc("5h"), usage.fiveHour, nil), (loc("Week"), usage.weekly, nil)]
        for model in usage.modelWeekly { items.append((loc("Week · %@", model.model), model.window, nil)) }
        if let credits = usage.credits {
            items.append((loc("Credits"), UsageWindow(usedPercent: credits.percent, windowMinutes: 0),
                          String(format: "$%.2f / $%.2f", credits.usedDollars, credits.limitDollars)))
        }
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], alignment: .leading, spacing: 6) {
            ForEach(items.indices, id: \.self) { meter(items[$0].0, items[$0].1, valueText: items[$0].2) }
        }
    }
    private func meter(_ label: String, _ window: UsageWindow?, valueText: String? = nil) -> some View {
        let stale = window?.isStale(at: now) ?? false
        let used = stale ? 0 : (window?.clamped ?? 0)
        let tint: Color = used >= 90 ? .red : (used >= 70 ? .orange : .green)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(label).font(.system(size: 10, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 0)
                Text(valueText ?? (window == nil ? "—" : "\(Int(used.rounded()))%")).font(.system(size: 10, weight: .semibold)).monospacedDigit()
            }
            ProgressView(value: used, total: 100).tint(tint).controlSize(.small)
            if let reset = UsageLimits.resetText(window?.resetsAt, now: now), !stale {
                Text(loc("Resets in %@", reset)).font(.system(size: 9)).foregroundStyle(.tertiary)
            }
        }.frame(maxWidth: .infinity)
    }
}

/// Small mark showing which agent a session belongs to.
struct AgentBadge: View {
    var agent: AgentKind
    var body: some View {
        let tint: Color = agent == .claude ? .orange : (agent == .codex ? .cyan : .purple)
        Text(agent.badge).font(.system(size: 8, weight: .heavy))
            .foregroundStyle(tint)
            .frame(width: 20, height: 14).background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 4))
            .help(agent.title)
    }
}

struct AgentRow: View {
    var session: AgentSession
    var now: Date
    var body: some View {
        HStack(spacing: 9) {
            StatusDot(status: session.status)
            AgentBadge(agent: session.agent)
            VStack(alignment: .leading, spacing: 1) {
                Text(session.project).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                Text(session.detail).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Text(ago(session.updated)).font(.system(size: 9)).foregroundStyle(.tertiary).monospacedDigit()
        }.padding(.vertical, 5).padding(.horizontal, 8).themeTile()
    }
    private func ago(_ date: Date) -> String {
        let seconds = Int(max(0, now.timeIntervalSince(date)))
        return seconds < 60 ? "now" : seconds < 3600 ? "\(seconds / 60)m" : "\(seconds / 3600)h"
    }
}

/// Session status dot. The pulse is a Core Animation layer animation, which the window server runs on its
/// own: the app does no per-frame work. (A SwiftUI repeatForever or symbol-effect pulse re-rendered the notch
/// every display frame, about 15% CPU while an agent worked with Agentic Coding open.)
struct StatusDot: View {
    var status: AgentStatus
    @Environment(\.notchReduceMotion) private var reduceMotion
    var body: some View {
        PulsingDot(color: status == .waiting ? .systemOrange : status == .working ? .systemGreen : .systemGray,
                   pulsing: status != .idle && !reduceMotion)
            .frame(width: 7, height: 7)
    }
}
private struct PulsingDot: NSViewRepresentable {
    var color: NSColor
    var pulsing: Bool
    func makeNSView(context: Context) -> NSView {
        let view = NSView(); view.wantsLayer = true
        view.layer?.cornerRadius = 3.5
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {
        guard let layer = view.layer else { return }
        layer.backgroundColor = color.cgColor
        let running = layer.animation(forKey: "pulse") != nil
        if pulsing && !running {
            let pulse = CABasicAnimation(keyPath: "opacity")
            pulse.fromValue = 1; pulse.toValue = 0.3; pulse.duration = 0.9
            pulse.autoreverses = true; pulse.repeatCount = .infinity
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(pulse, forKey: "pulse")
        } else if !pulsing && running { layer.removeAnimation(forKey: "pulse") }
    }
}

struct PermissionCard: View {
    var permission: AgentPermission
    @ObservedObject var service: AgentService
    /// Buttons ignore clicks for a moment after the card appears, so a click aimed at something else as
    /// the notch opens under the pointer can't land on Allow.
    @State private var armed = false
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5) {
                Image(systemName: "laptopcomputer").foregroundStyle(.orange)
                Text(loc("%@ wants to use ", permission.project)).foregroundStyle(.secondary) + Text(permission.tool).bold()
            }.font(.system(size: 11)).lineLimit(1)
            // The whole request, never truncated: what you see is exactly what Allow approves.
            ScrollView(.vertical) {
                Text(permission.summary).font(.system(size: 10, design: .monospaced)).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }.frame(maxHeight: 58).fixedSize(horizontal: false, vertical: true).padding(7)
                .background(.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))
            HStack(spacing: 6) {
                capsule("Terminal", fill: .white.opacity(0.1), text: .secondary) { service.answer(permission, allow: nil) }.help("Answer in \(permission.agent.title) instead")
                Spacer()
                capsule("Deny", fill: .white.opacity(0.14), text: .white) { if service.stillWaiting(permission) { service.answer(permission, allow: false) } }
                if let rule = permission.rule {
                    capsule("Always", fill: .white.opacity(0.14), text: .orange) { service.alwaysAllow(permission) }
                        .help("Allow, and always allow exactly \(rule) (saved to ~/.claude/settings.json)")
                }
                capsule("Allow", fill: Theme.accent, text: Theme.onAccent) { if service.stillWaiting(permission) { service.answer(permission, allow: true) } }
            }.disabled(!armed).opacity(armed ? 1 : 0.6)
        }.padding(9).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
            .task(id: permission.id) { armed = false; try? await Task.sleep(nanoseconds: 400_000_000); armed = true }
    }
    private func capsule(_ title: String, fill: Color, text: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(text)
                .padding(.horizontal, 12).padding(.vertical, 4).background(fill, in: Capsule())
        }.buttonStyle(.pressable)
    }
}

/// "Claude has a question for you": one tap goes to the chat; nothing is answered from the notch.
struct QuestionCard: View {
    var question: AgentQuestion
    var count: Int
    @ObservedObject var service: AgentService
    var body: some View {
        Button { service.openQuestion(question) } label: {
            HStack(spacing: 12) {
                Image(systemName: "bubble.left.and.text.bubble.right.fill").font(.system(size: 20)).foregroundStyle(.orange)
                    .frame(width: 40, height: 40).background(.orange.opacity(0.16), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(loc("%@ has a question for you", question.agent.title)).font(.system(size: 14, weight: .semibold))
                    Text(count > 1 ? loc("%@ · +%d more", question.project, count - 1) : question.project).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Text("Open chat").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 12).padding(.vertical, 5).background(Theme.accent, in: Capsule())
            }.padding(12).frame(maxWidth: .infinity).themeTile(radius: Theme.tileRadius).contentShape(Rectangle())
        }.buttonStyle(.pressable)
    }
}

/// The "playing" waveform with Apple's variable-color effect, hosted in its own small NSHostingView.
/// Inline in the notch, the repeating symbol effect made SwiftUI lay out the whole notch every display
/// frame while anything played (about 22% CPU); isolated, each frame only touches this glyph.
struct PlayingWaveform: NSViewRepresentable {
    var size: CGFloat
    var color: Color
    var active: Bool
    private var glyph: AnyView {
        AnyView(Image(systemName: "waveform").font(.system(size: size, weight: .semibold)).foregroundStyle(color)
            .symbolEffect(.variableColor.iterative, options: .repeating, isActive: active)
            .fixedSize().environment(\.colorScheme, .dark))
    }
    /// Lets clicks and drags reach the notch underneath, as the inline glyph did.
    final class Host: NSHostingView<AnyView> {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
    /// The inputs last given to the hosted glyph.
    final class Coordinator { var shown: (size: CGFloat, color: Color, active: Bool)? }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> Host {
        let view = Host(rootView: glyph)
        // Don't report size changes upward: the outer notch never re-lays out for this glyph.
        view.sizingOptions = []
        context.coordinator.shown = (size, color, active)
        return view
    }
    /// The notch and the media peek re-render for many unrelated changes; only rebuild the glyph when its own
    /// inputs change, so those renders don't also re-render the hosted view.
    func updateNSView(_ view: Host, context: Context) {
        if let shown = context.coordinator.shown, shown.size == size, shown.color == color, shown.active == active { return }
        context.coordinator.shown = (size, color, active)
        view.rootView = glyph
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: Host, context: Context) -> CGSize? { nsView.fittingSize }
}
