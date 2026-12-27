import SwiftUI
import AuthenticationServices

/// Optional account sheet. Playing as a guest is the default and loses
/// nothing in the game; an account only keeps this device's picks and
/// streak identity attached to you across reinstalls and new phones.
struct AccountSheet: View {
    @EnvironmentObject private var store: GameStore
    @EnvironmentObject private var auth: AuthManager
    @EnvironmentObject private var language: LanguageManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    let theme: Theme

    @State private var email = ""
    @State private var password = ""
    @State private var creatingAccount = false
    @State private var confirmDelete = false
    @State private var showHomePicker = false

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
                    homeCountryCard
                    languageCard
                    if let message = auth.message {
                        Text(message)
                            .font(TypeStyle.body(13, weight: .semibold))
                            .foregroundColor(theme.orange)
                            .multilineTextAlignment(.center)
                    }
                    Text(language.t("account.footer"))
                        .font(TypeStyle.body(12))
                        .foregroundColor(theme.muted)
                        .multilineTextAlignment(.center)
                }
                .padding(16)
            }
            .background(theme.bg)
            .navigationTitle(language.t("common.account"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.t("common.close")) { dismiss() }
                        .foregroundColor(theme.orange)
                }
            }
            .confirmationDialog(
                language.t("account.deleteTitle"),
                isPresented: $confirmDelete,
                titleVisibility: .visible
            ) {
                Button(language.t("account.delete"), role: .destructive) {
                    Task {
                        if await auth.deleteAccount() { dismiss() }
                    }
                }
                Button(language.t("common.cancel"), role: .cancel) {}
            } message: {
                Text(language.t("account.deleteBody"))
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
                    Text(language.t("account.deviceLinked"))
                        .font(TypeStyle.body(13.5, weight: .semibold))
                        .foregroundColor(theme.text)
                    Text(language.t(user.linkedDevices == 1 ? "account.linkedDeviceOne" : "account.linkedDevices", "\(user.linkedDevices)"))
                        .font(TypeStyle.body(12))
                        .foregroundColor(theme.muted)
                }
                Spacer()
            }
            Button {
                auth.signOut()
            } label: {
                Text(language.t("account.signOut"))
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
                Text(language.t("account.delete"))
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
            case "email": return language.t("account.providerEmail")
            default: return provider.capitalized
            }
        }
        guard !names.isEmpty else { return user.email }
        return language.t("account.signedInWith", names.joined(separator: ", "))
    }

    // MARK: - Guest / sign in

    private var guestCard: some View {
        SectionCard(theme: theme, title: language.t("account.guestTitle"),
                    subtitle: language.t("account.guestSubtitle")) {
            HStack(spacing: 10) {
                Image(systemName: "person.crop.circle")
                    .font(.system(size: 22))
                    .foregroundColor(theme.muted)
                Text(language.t("account.guestCarry"))
                    .font(TypeStyle.body(13))
                    .foregroundColor(theme.muted)
                Spacer()
            }
        }
    }

    private var signInCard: some View {
        SectionCard(theme: theme, title: language.t("common.signIn")) {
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
                    Text(language.t("account.continueGoogle"))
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
                    title: language.t(creatingAccount ? "account.createWithEmail"
                                           : "account.signInWithEmail")) {
            TextField(language.t("account.email"), text: $email)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .autocapitalization(.none)
                .autocorrectionDisabled()
                .padding(12)
                .background(theme.surface2)
                .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius,
                                             style: .continuous))
                .foregroundColor(theme.text)
            SecureField(language.t("account.password"), text: $password)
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
                Text(language.t(auth.isWorking ? "account.working"
                     : (creatingAccount ? "account.create" : "common.signIn")))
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
                Text(language.t(creatingAccount
                     ? "account.alreadyHave"
                     : "account.newHere"))
                    .font(TypeStyle.body(13, weight: .semibold))
                    .foregroundColor(theme.orange)
            }
        }
    }

    // MARK: - Home country

    private var homeCountryCard: some View {
        SectionCard(theme: theme, title: language.t("defend.settingTitle"),
                    subtitle: language.t("defend.settingBody")) {
            HStack(spacing: 12) {
                Image(systemName: "shield.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(theme.lime)
                if let home = store.homeCountry {
                    Text("\(home.flag)  \(home.localizedName)")
                        .font(TypeStyle.heading(19))
                        .foregroundColor(theme.text)
                } else {
                    Text(language.t("defend.none"))
                        .font(TypeStyle.body(14))
                        .foregroundColor(theme.muted)
                }
                Spacer()
                Button {
                    showHomePicker = true
                } label: {
                    Text(language.t(store.homeCountry == nil ? "defend.pick" : "defend.change"))
                        .font(TypeStyle.heading(14))
                        .foregroundColor(theme.limeText)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(theme.lime)
                        .clipShape(Capsule())
                }
            }
        }
        .sheet(isPresented: $showHomePicker) {
            CountryPickerSheet(theme: theme, mode: .home) { country in
                store.setHomeCountry(country)
            }
            .environmentObject(store)
            .environmentObject(language)
            .environment(\.layoutDirection, language.lang.layoutDirection)
        }
    }

    // MARK: - Language

    private var languageCard: some View {
        SectionCard(theme: theme, title: language.t("language.title"),
                    subtitle: language.t("language.subtitle")) {
            Picker(language.t("language.title"), selection: $language.pref) {
                Text(language.t("language.system")).tag(LanguagePref.system)
                Text(language.t("language.arabic")).tag(LanguagePref.arabic)
                Text(language.t("language.english")).tag(LanguagePref.english)
            }
            .pickerStyle(.segmented)
        }
    }
}
