import SwiftUI

struct ConnectionsOverlay: View {
    let connections: [IdeaConnection]
    @ObservedObject var ideaVM: IdeaCanvasViewModel

    var body: some View {
        ZStack {
            ForEach(connections, id: \.objectID) { connection in
                if connection.fromIdea != nil && connection.toIdea != nil {
                    ConnectionLineWithMenu(connection: connection, ideaVM: ideaVM)
                }
            }
        }
    }
}

struct ConnectionLineWithMenu: View {
    @ObservedObject var connection: IdeaConnection
    @ObservedObject var ideaVM: IdeaCanvasViewModel
    @ObservedObject var fromIdea: Idea
    @ObservedObject var toIdea: Idea

    init(connection: IdeaConnection, ideaVM: IdeaCanvasViewModel) {
        self.connection = connection
        self.ideaVM = ideaVM
        self.fromIdea = connection.fromIdea!
        self.toIdea = connection.toIdea!
    }

    private var lineColor: Color {
        Color(hex: connection.color ?? "#808080")
    }

    private var strokeStyle: StrokeStyle {
        let width = connection.lineWidth > 0 ? connection.lineWidth : 2
        switch connection.lineStyle ?? "solid" {
        case "dotted":
            return StrokeStyle(lineWidth: width, lineCap: .round, dash: [2, 6])
        case "dashed":
            return StrokeStyle(lineWidth: width, lineCap: .round, dash: [8, 6])
        default:
            return StrokeStyle(lineWidth: width, lineCap: .round)
        }
    }

    private let connectionColors = [
        "#808080",  // Gray
        "#007AFF",  // Blue
        "#34C759",  // Green
        "#FF9500",  // Orange
        "#FF3B30",  // Red
        "#AF52DE"   // Purple
    ]

    var body: some View {
        ZStack {
            // Invisible wider hit area
            CurvedLine(
                from: CGPoint(x: fromIdea.positionX, y: fromIdea.positionY),
                to: CGPoint(x: toIdea.positionX, y: toIdea.positionY)
            )
            .stroke(Color.clear, lineWidth: 20)
            .contentShape(
                CurvedLine(
                    from: CGPoint(x: fromIdea.positionX, y: fromIdea.positionY),
                    to: CGPoint(x: toIdea.positionX, y: toIdea.positionY)
                )
                .stroke(style: StrokeStyle(lineWidth: 20))
            )

            // Visible line
            ConnectionPath(
                from: CGPoint(x: fromIdea.positionX, y: fromIdea.positionY),
                to: CGPoint(x: toIdea.positionX, y: toIdea.positionY),
                color: lineColor,
                strokeStyle: strokeStyle
            )
            .allowsHitTesting(false)
        }
        .contextMenu {
            // Line style
            Menu("Line Style") {
                Button {
                    ideaVM.updateConnection(connection, lineStyle: "solid")
                } label: {
                    HStack {
                        Text("Solid")
                        if connection.lineStyle == "solid" || connection.lineStyle == nil {
                            Image(systemName: "checkmark")
                        }
                    }
                }
                Button {
                    ideaVM.updateConnection(connection, lineStyle: "dashed")
                } label: {
                    HStack {
                        Text("Dashed")
                        if connection.lineStyle == "dashed" {
                            Image(systemName: "checkmark")
                        }
                    }
                }
                Button {
                    ideaVM.updateConnection(connection, lineStyle: "dotted")
                } label: {
                    HStack {
                        Text("Dotted")
                        if connection.lineStyle == "dotted" {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }

            // Color
            Menu("Color") {
                ForEach(connectionColors, id: \.self) { color in
                    Button {
                        ideaVM.updateConnection(connection, color: color)
                    } label: {
                        HStack {
                            Circle()
                                .fill(Color(hex: color))
                                .frame(width: 12, height: 12)
                            Text(colorName(for: color))
                            if connection.color == color {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }

            // Line width
            Menu("Thickness") {
                ForEach([1.0, 2.0, 3.0, 4.0, 6.0], id: \.self) { width in
                    Button {
                        ideaVM.updateConnection(connection, lineWidth: width)
                    } label: {
                        HStack {
                            Text(thicknessName(for: width))
                            if connection.lineWidth == width {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }

            Divider()

            Button(role: .destructive) {
                ideaVM.deleteConnection(connection)
            } label: {
                Label("Delete Connection", systemImage: "trash")
            }
        }
    }

    private func colorName(for hex: String) -> String {
        switch hex {
        case "#808080": return "Gray"
        case "#007AFF": return "Blue"
        case "#34C759": return "Green"
        case "#FF9500": return "Orange"
        case "#FF3B30": return "Red"
        case "#AF52DE": return "Purple"
        default: return "Custom"
        }
    }

    private func thicknessName(for width: Double) -> String {
        switch width {
        case 1: return "Thin"
        case 2: return "Normal"
        case 3: return "Medium"
        case 4: return "Thick"
        case 6: return "Heavy"
        default: return "\(Int(width))pt"
        }
    }
}

struct ConnectionPath: View {
    let from: CGPoint
    let to: CGPoint
    let color: Color
    let strokeStyle: StrokeStyle

    var body: some View {
        ZStack {
            // Curved line
            CurvedLine(from: from, to: to)
                .stroke(color.opacity(0.7), style: strokeStyle)

            // Start circle
            Circle()
                .fill(color.opacity(0.8))
                .frame(width: max(8, strokeStyle.lineWidth * 3), height: max(8, strokeStyle.lineWidth * 3))
                .position(from)

            // End circle
            Circle()
                .fill(color.opacity(0.8))
                .frame(width: max(8, strokeStyle.lineWidth * 3), height: max(8, strokeStyle.lineWidth * 3))
                .position(to)
        }
    }
}

struct CurvedLine: Shape {
    let from: CGPoint
    let to: CGPoint

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: from)

        let controlPoint1 = CGPoint(
            x: from.x + (to.x - from.x) * 0.5,
            y: from.y
        )
        let controlPoint2 = CGPoint(
            x: from.x + (to.x - from.x) * 0.5,
            y: to.y
        )
        path.addCurve(to: to, control1: controlPoint1, control2: controlPoint2)

        return path
    }
}

// Preview line for connection mode (while selecting second idea)
struct ConnectionPreviewLine: View {
    let from: CGPoint
    let to: CGPoint

    var body: some View {
        Canvas { context, size in
            var path = Path()
            path.move(to: from)
            path.addLine(to: to)

            context.stroke(
                path,
                with: .color(.accentColor.opacity(0.6)),
                style: StrokeStyle(lineWidth: 2, dash: [5, 5])
            )
        }
        .allowsHitTesting(false)
    }
}
