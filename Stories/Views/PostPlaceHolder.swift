import SwiftUI

struct PostPlaceHolder: View {
    
    var body: some View {
        VStack(spacing: .sm) {
            VStack(spacing: .xs) {
                userView
                captionView
            }
            .padding(.horizontal, .lg)
            imageView
        }
        .foregroundStyle(.backgroundSecondary)
    }
    
    private var userView: some View {
        HStack(spacing: .xs) {
            Circle()
                .frame(width: 32, height: 32)
            VStack(alignment: .leading,
                   spacing: .twoXs) {
                Capsule()
                    .frame(width: 120, height: 12)
                Capsule()
                    .frame(width: 32, height: 12)
            }
        }
        .frame(maxWidth: .infinity,
               alignment: .leading)
    }
    
    private var captionView: some View {
        VStack(alignment: .leading,
               spacing: .twoXs) {
            Capsule()
                .frame(width: 220,
                       height: 12)
            Capsule()
                .frame(width: 180,
                       height: 12)
        }
        .frame(maxWidth: .infinity,
               alignment: .leading)
    }
    
    private var imageView: some View {
        ZStack(alignment: .bottomTrailing) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 16)
                    .frame(height: 360)
                RoundedRectangle(cornerRadius: 8)
                    .foregroundStyle(.backgroundPrimary)
                    .frame(width: 100, height: 130)
                    .padding(.lg)
            }
            VStack(spacing: .md) {
                ForEach(0..<3) { _ in
                    Circle().frame(width: 32, height: 32)
                        .foregroundStyle(.backgroundPrimary)
                }
            }.padding(.lg)
        }
    }
}


#Preview {
    ScrollView(.vertical, showsIndicators: false) {
        LazyVStack(spacing: .xl) {
            ForEach(0..<20) { _ in
                PostPlaceHolder()
            }
        }
    }
}
