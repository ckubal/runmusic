import SwiftUI

struct BannerView: View {
    let icon: String
    let iconColor: Color
    let title: String
    let subtitle: String
    let buttonText: String
    let buttonColor: Color
    let action: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(iconColor)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.custom("Helvetica Neue", size: 16))
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)
                
                Text(subtitle)
                    .font(.custom("Helvetica Neue", size: 13))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            Button(buttonText) {
                action()
            }
            .font(.custom("Helvetica Neue", size: 14))
            .fontWeight(.semibold)
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(buttonColor)
            .cornerRadius(20)
        }
        .padding(16)
        .background(buttonColor.opacity(0.1))
        .cornerRadius(12)
        .padding(.horizontal, 20)
    }
}