import SwiftUI
import AuthenticationServices

/// Optional account sheet. Playing as a guest is the default and loses
/// nothing in the game; an account only keeps this device's picks and
/// streak identity attached to you across reinstalls and new phones.
struct AccountSheet: View {
    @EnvironmentObject private var auth: AuthManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    let theme: Theme

    @State private var email = ""
    @State private var password = ""
    @State private var creatingAccount = false
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let user = auth.user {
                        signedInCard(user)
                    } else {
                        guestCard
                        signInCard
                        emailCard
                    }
                    if let message = auth.message {
                        Text(message)
                            .font(TypeStyle.body(13, weight: .semibold))
                            .foregroundColor(theme.orange)
                            .multilineTextAlignment(.center)
                    }
                    Text("An account never changes voting: one vote and one guess per day for everyone, signed in or not.")
                        .font(TypeStyle.body(12))
                        .foregroundColor(theme.muted)
                        .multilineTextAlignment(.center)
                }
                .padding(16)
            }
            .background(theme.bg)
            .navigationTitle("Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .foregroundColor(theme.orange)
                }
            }
            .confirmationDialog(
                "Delete your account?",
                isPresented: $confirmDelete,
                titleVisibility: .visible
            ) {
                Button("Delete account", role: .destructive) {
                    Task {
                        if await auth.deleteAccount() { dismiss() }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes your account, its sign-ins, and the votes and guesses linked to it. This cannot be undone. You can keep playing as a guest.")
            }
        }
        .presentationDetents([.large])
    }

    // MARK: - Signed in

    private func signedInCard(_ user: AccountUser) -> some View {
        SectionCard(theme: theme, title: user.label,
                    subtitle: signedInSubtitle(user)) {
            HStack(spacing: 10) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 22))
                    .foregroundColor(theme.lime)
                VStack(alignment: .leading, spacing: 2) {
                    Text("This device is linked to your account.")
                        .font(TypeStyle.body(13.5, weight: .semibold))
                        .foregroundColor(theme.text)
                    Text("\(user.linkedDevices) linked device\(user.linkedDevices == 1 ? "" : "s")")
                        .font(TypeStyle.body(12))
                        .foregroundColor(theme.muted)
                }
                Spacer()
            }
            Button {
                auth.signOut()
            } label: {
                Text("Sign out")
                    .font(TypeStyle.body(14, weight: .bold))
                    .foregroundColor(theme.text)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(theme.surface2)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius,
                                                 style: .continuous))
            }
            Button(role: .destructive) {
                confirmDelete = true
            } label: {
                Text("Delete account")
                    .font(TypeStyle.body(14, weight: .bold))
                    .foregroundColor(theme.orange)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
            }
            .disabled(auth.isWorking)
        }
    }

    private func signedInSubtitle(_ user: AccountUser) -> String? {
        let names = user.providers.map { provider in
            switch provider {
            case "apple": return "Apple"
            case "google": return "Google"
            case "email": return "Email"
            default: return provider.capitalized
            }
        }
        guard !names.isEmpty else { return user.email }
        return "Signed in with " + names.joined(separator: ", ")
    }

    // MARK: - Guest / sign in

    private var guestCard: some View {
        SectionCard(theme: theme, title: "Playing as a guest",
                    subtitle: "No account needed. Sign in only if you want your picks and streak kept when you reinstall or change phones.") {
            HStack(spacing: 10) {
                Image(systemName: "person.crop.circle")
                    .font(.system(size: 22))
                    .foregroundColor(theme.muted)
                Text("Your current picks carry over when you sign in on this device.")
                    .font(TypeStyle.body(13))
                    .foregroundColor(theme.muted)
                Spacer()
            }
        }
    }

    private var signInCard: some View {
        SectionCard(theme: theme, title: "Sign in") {
            SignInWithAppleButton(.signIn) { request in
                request.requestedScopes = [.fullName, .email]
            } onCompletion: { result in
                auth.handleApple(result)
            }
            .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
            .frame(height: 48)
            .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius,
                                         style: .continuous))
            .disabled(auth.isWorking)

            Button {
                auth.signInWithGoogle()
            } label: {
                HStack(spacing: 10) {
                    Text("G")
                        .font(TypeStyle.body(17, weight: .heavy))
                    Text("Continue with Google")
                        .font(TypeStyle.body(15, weight: .semibold))
                }
                .foregroundColor(theme.text)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(theme.surface2)
                .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius,
                                             style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius,
                                           style: .continuous)
                    .stroke(theme.border, lineWidth: 1))
            }
            .disabled(auth.isWorking)
        }
    }

    private var emailCard: some View {
        SectionCard(theme: theme,
                    title: creatingAccount ? "Create account with email"
                                           : "Sign in with email") {
            TextField("Email", text: $email)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .autocapitalization(.none)
                .autocorrectionDisabled()
                .padding(12)
                .background(theme.surface2)
                .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius,
                                             style: .continuous))
                .foregroundColor(theme.text)
            SecureField("Password", text: $password)
                .textContentType(creatingAccount ? .newPassword : .password)
                .padding(12)
                .background(theme.surface2)
                .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius,
                                             style: .continuous))
                .foregroundColor(theme.text)
            Button {
                Task {
                    if creatingAccount {
                        await auth.register(email: email, password: password)
                    } else {
                        await auth.login(email: email, password: password)
                    }
                    if auth.isSignedIn { password = "" }
                }
            } label: {
                Text(auth.isWorking ? "Working…"
                     : (creatingAccount ? "Create account" : "Sign in"))
                    .font(TypeStyle.body(15, weight: .bold))
                    .foregroundColor(Color(hex: 0x0A0A12))
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(theme.lime)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius,
                                                 style: .continuous))
            }
            .disabled(auth.isWorking || email.isEmpty || password.isEmpty)

            Button {
                creatingAccount.toggle()
                auth.message = nil
            } label: {
                Text(creatingAccount
                     ? "Already have an account? Sign in"
                     : "New here? Create an account")
                    .font(TypeStyle.body(13, weight: .semibold))
                    .foregroundColor(theme.orange)
            }
        }
    }
}
