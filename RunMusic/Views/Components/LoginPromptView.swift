import SwiftUI

struct LoginPromptView: View {
    let onDismiss: () -> Void
    @EnvironmentObject var authViewModel: AuthViewModel
    
    var body: some View {
        VStack {
            Spacer()
            
            Text("sign in to runmusic")
                .font(.title)
                .bold()
                .padding(.bottom, 20)
            
            VStack(spacing: 16) {
                // Apple Sign In
                Button {
                    Task {
                        authViewModel.startAppleSignIn()
                        // Wait for Apple sign-in completion
                        while authViewModel.authSheetState == .authenticating {
                            try? await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds
                        }
                        if authViewModel.authSheetState == .successful {
                            onDismiss()
                        }
                    }
                } label: {
                    HStack {
                        Image(systemName: "applelogo")
                            .font(.title2)
                        Text("continue with apple")
                            .font(.headline)
                            .padding(.vertical, 8)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.black)
                    .foregroundColor(.white)
                    .cornerRadius(12)
                }
                .disabled(authViewModel.authSheetState == .authenticating)
                
                // Google Sign In
                Button {
                    Task {
                        await authViewModel.signInWithGoogle()
                        onDismiss()
                    }
                } label: {
                    HStack {
                        Image("google_logo") // Assuming you have a Google logo asset
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 24, height: 24)
                        Text("continue with google")
                            .font(.headline)
                            .padding(.vertical, 8)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.white)
                    .foregroundColor(.black)
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                    )
                }
                .disabled(authViewModel.isLoading)
            }
            .padding(.horizontal, 20)
            
            Spacer()
            
            Button("no thanks, continue without signing in") {
                onDismiss()
            }
            .font(.subheadline)
            .foregroundColor(.gray)
            .padding(.bottom, 20)
        }
    }
}