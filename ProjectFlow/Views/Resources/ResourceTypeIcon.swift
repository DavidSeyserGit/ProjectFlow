import SwiftUI

struct ResourceTypeIcon: View {
    let resource: Resource
    var size: IconSize = .small

    enum IconSize {
        case small, medium, large

        var dimension: CGFloat {
            switch self {
            case .small: return 32
            case .medium: return 48
            case .large: return 80
            }
        }

        var iconSize: CGFloat {
            switch self {
            case .small: return 14
            case .medium: return 20
            case .large: return 32
            }
        }

        var cornerRadius: CGFloat {
            switch self {
            case .small: return 6
            case .medium: return 8
            case .large: return 12
            }
        }
    }

    private var resourceType: ResourceType {
        ResourceType.from(fileExtension: resource.fileExtension ?? "")
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size.cornerRadius)
                .fill(resourceType.color.opacity(0.15))

            Image(systemName: resourceType.icon)
                .font(.system(size: size.iconSize, weight: .medium))
                .foregroundStyle(resourceType.color)
        }
        .frame(width: size.dimension, height: size.dimension)
    }
}

struct ResourceTypeIconPreview: View {
    var body: some View {
        HStack(spacing: 20) {
            ForEach(ResourceType.allCases, id: \.self) { type in
                VStack {
                    ZStack {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(type.color.opacity(0.15))

                        Image(systemName: type.icon)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(type.color)
                    }
                    .frame(width: 32, height: 32)

                    Text(type.displayName)
                        .font(.caption2)
                }
            }
        }
        .padding()
    }
}

#Preview {
    ResourceTypeIconPreview()
}
