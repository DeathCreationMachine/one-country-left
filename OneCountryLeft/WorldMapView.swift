import SwiftUI

/// Flat pale-land world map rendered from bundled Natural Earth polygons in a
/// SwiftUI Canvas. Pinch to zoom, drag to pan, tap a country to select it.
struct WorldMapView: View {
    @EnvironmentObject private var store: GameStore
    @Binding var selected: Country?
    let theme: Theme

    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    private let centerLatitude: Double = 14
    private let latitudeSpan: Double = 146 // 86N to 60S

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            Canvas { context, canvasSize in
                draw(in: context, size: canvasSize)
            }
            .background(theme.ocean)
            .gesture(dragGesture(size: size))
            .simultaneousGesture(magnificationGesture)
            .overlay(alignment: .topTrailing) {
                if scale > 1.05 || offset != .zero {
                    Button {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            scale = 1
                            lastScale = 1
                            offset = .zero
                            lastOffset = .zero
                        }
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(theme.text)
                            .padding(8)
                            .background(theme.surface.opacity(0.92))
                            .clipShape(Circle())
                            .overlay(Circle().stroke(theme.border, lineWidth: 1))
                    }
                    .padding(10)
                }
            }
        }
    }

    // MARK: - Projection

    private func unit(for size: CGSize) -> CGFloat {
        size.width / 360.0
    }

    private func point(longitude: Double, latitude: Double, size: CGSize) -> CGPoint {
        let u = unit(for: size) * scale
        let x = size.width / 2 + CGFloat(longitude) * u + offset.width
        let y = size.height / 2 - CGFloat(latitude - centerLatitude) * u + offset.height
        return CGPoint(x: x, y: y)
    }

    private func coordinate(at location: CGPoint, size: CGSize) -> (lon: Double, lat: Double) {
        let u = unit(for: size) * scale
        let lon = Double((location.x - size.width / 2 - offset.width) / u)
        let lat = centerLatitude - Double((location.y - size.height / 2 - offset.height) / u)
        return (lon, lat)
    }

    // MARK: - Drawing

    private func draw(in context: GraphicsContext, size: CGSize) {
        // Ocean dot grid.
        let spacing: CGFloat = 26
        var dotPath = Path()
        var x: CGFloat = spacing / 2
        while x < size.width {
            var y: CGFloat = spacing / 2
            while y < size.height {
                dotPath.addEllipse(in: CGRect(x: x - 1.1, y: y - 1.1, width: 2.2, height: 2.2))
                y += spacing
            }
            x += spacing
        }
        context.fill(dotPath, with: .color(theme.oceanDot))

        let eliminated = store.eliminatedIDs
        for country in store.countries {
            let isOut = eliminated.contains(country.id)
            let isSelected = selected?.id == country.id
            let isMyVote = store.myVoteID == country.id
            let isMyGuess = store.myGuessID == country.id

            var path = Path()
            for ring in country.polygons {
                var started = false
                for vertex in ring where vertex.count >= 2 {
                    let p = point(longitude: vertex[0], latitude: vertex[1], size: size)
                    if started {
                        path.addLine(to: p)
                    } else {
                        path.move(to: p)
                        started = true
                    }
                }
                path.closeSubpath()
            }

            let bounds = path.boundingRect
            let tiny = !country.hasPolygon || max(bounds.width, bounds.height) < 5

            if tiny {
                let center = point(longitude: country.longitude, latitude: country.latitude, size: size)
                let radius: CGFloat = isSelected ? 5.5 : 3.2
                let dot = Path(ellipseIn: CGRect(
                    x: center.x - radius, y: center.y - radius,
                    width: radius * 2, height: radius * 2))
                let fill: Color = isSelected ? theme.orange : (isOut ? theme.eliminated : theme.land)
                context.fill(dot, with: .color(fill))
                context.stroke(dot, with: .color(isOut ? theme.eliminatedBorder : theme.landBorder),
                               lineWidth: 0.8)
            } else {
                let fill: Color
                if isSelected {
                    fill = theme.orange
                } else if isOut {
                    fill = theme.eliminated
                } else {
                    fill = theme.land
                }
                context.fill(path, with: .color(fill), style: FillStyle(eoFill: true))
                let strokeColor: Color
                if isMyVote && !isSelected {
                    strokeColor = theme.lime
                } else if isOut {
                    strokeColor = theme.eliminatedBorder
                } else {
                    strokeColor = theme.landBorder
                }
                context.stroke(path, with: .color(strokeColor),
                               lineWidth: isMyVote && !isSelected ? 1.8 : 0.7)
                if isMyGuess && !isSelected && !isOut {
                    context.stroke(path, with: .color(theme.orange),
                                   style: StrokeStyle(lineWidth: 1.4, dash: [4, 3]))
                }
            }

            if isOut && scale > 1.6 {
                let center = point(longitude: country.longitude, latitude: country.latitude, size: size)
                if center.x > -20 && center.x < size.width + 20 &&
                    center.y > -20 && center.y < size.height + 20 {
                    let label = Text("✕").font(.system(size: 11, weight: .heavy))
                        .foregroundColor(theme.orange)
                    context.draw(label, at: center)
                }
            }
        }

        if let selected = selected {
            let center = point(longitude: selected.longitude, latitude: selected.latitude, size: size)
            let pin = Path(ellipseIn: CGRect(x: center.x - 4, y: center.y - 4, width: 8, height: 8))
            context.fill(pin, with: .color(theme.orange))
            context.stroke(pin, with: .color(theme.bg), lineWidth: 1.6)
        }
    }

    // MARK: - Gestures + hit testing

    private func dragGesture(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let dx = value.translation.width
                let dy = value.translation.height
                if abs(dx) + abs(dy) > 4 {
                    offset = clampedOffset(
                        CGSize(width: lastOffset.width + dx, height: lastOffset.height + dy),
                        size: size)
                }
            }
            .onEnded { value in
                let dx = value.translation.width
                let dy = value.translation.height
                if abs(dx) + abs(dy) <= 6 {
                    select(at: value.location, size: size)
                } else {
                    lastOffset = offset
                }
            }
    }

    private var magnificationGesture: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                scale = min(max(lastScale * value, 1), 9)
            }
            .onEnded { _ in
                lastScale = scale
                if scale <= 1.01 {
                    withAnimation(.easeOut(duration: 0.2)) {
                        offset = .zero
                    }
                    lastOffset = .zero
                }
            }
    }

    private func clampedOffset(_ proposed: CGSize, size: CGSize) -> CGSize {
        let maxX = size.width * (scale - 1) / 2 + 40
        let mapHeight = CGFloat(latitudeSpan) * unit(for: size) * scale
        let maxY = max(0, (mapHeight - size.height) / 2) + 40
        return CGSize(
            width: min(max(proposed.width, -maxX), maxX),
            height: min(max(proposed.height, -maxY), maxY))
    }

    private func select(at location: CGPoint, size: CGSize) {
        let target = coordinate(at: location, size: size)
        // Exact polygon hit first (smallest containing country wins, so
        // enclaves like Lesotho beat South Africa).
        var best: Country?
        var bestArea = Double.greatestFiniteMagnitude
        for country in store.countries where country.hasPolygon {
            if contains(country: country, lon: target.lon, lat: target.lat) {
                let area = polygonArea(country)
                if area < bestArea {
                    bestArea = area
                    best = country
                }
            }
        }
        if let best = best {
            selected = best
            return
        }
        // Nearest-centroid fallback for islands and coastal taps.
        let threshold = max(2.2, Double(26 / (unit(for: size) * scale)))
        var nearest: Country?
        var nearestDistance = Double.greatestFiniteMagnitude
        for country in store.countries {
            let dLon = (country.longitude - target.lon) * cos(target.lat * Double.pi / 180)
            let dLat = country.latitude - target.lat
            let distance = (dLon * dLon + dLat * dLat).squareRoot()
            if distance < nearestDistance {
                nearestDistance = distance
                nearest = country
            }
        }
        if nearestDistance <= threshold {
            selected = nearest
        } else {
            selected = nil
        }
    }

    private func polygonArea(_ country: Country) -> Double {
        var total = 0.0
        for ring in country.polygons {
            var area = 0.0
            if ring.count > 2 {
                for index in 0..<(ring.count - 1) {
                    area += ring[index][0] * ring[index + 1][1] - ring[index + 1][0] * ring[index][1]
                }
            }
            total += abs(area / 2)
        }
        return total
    }

    /// Even-odd ray casting across all rings (holes handled correctly).
    private func contains(country: Country, lon: Double, lat: Double) -> Bool {
        var inside = false
        for ring in country.polygons where ring.count > 2 {
            var j = ring.count - 1
            for i in 0..<ring.count {
                let xi = ring[i][0], yi = ring[i][1]
                let xj = ring[j][0], yj = ring[j][1]
                if (yi > lat) != (yj > lat) {
                    let xCross = xi + (lat - yi) / (yj - yi) * (xj - xi)
                    if lon < xCross { inside.toggle() }
                }
                j = i
            }
        }
        return inside
    }
}
