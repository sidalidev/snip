import SwiftUI

struct AboutView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 88, height: 88)
            Text("Snip")
                .font(.system(size: 22, weight: .semibold))
            Text("Version \(AppModel.version)")
                .font(.system(size: 12))
                .foregroundStyle(Color.secondaryText)
            Text("Your videos never leave your Mac. Snip has no account and no tracking; it only contacts GitHub to check for updates.")
                .font(.system(size: 13))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 8)
            Link("Source code on GitHub", destination: URL(string: "https://github.com/sidalidev/snip")!)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.bruyere)
            Text("MIT License")
                .font(.system(size: 12))
                .foregroundStyle(Color.secondaryText)
        }
        .padding(28)
        .frame(width: 340)
        .background(Color.snipBackground)
        .tint(.bruyere)
    }
}
