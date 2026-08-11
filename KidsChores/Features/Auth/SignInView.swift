//
//  SignInView.swift
//  KidsChores
//
//  Launch-with-no-session screen (ios-prd §5). Sign in with Apple is the primary
//  path (HIG); email/password sits below it. Apple requires the "Sign in with
//  Apple" capability on the target — it compiles without it, but only works once
//  the capability is added in Signing & Capabilities.
//

import SwiftUI
import AuthenticationServices

struct SignInView: View {
    @Environment(AppSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var model: AuthViewModel?
    @State private var appeared = false
    @State private var showLink = false

    var body: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 24)
            header
            Spacer(minLength: 24)
            if let model {
                form(model)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 16)
            }
            Spacer(minLength: 24)
        }
        .padding(24)
        // Keep the form a readable, centered column on iPad instead of letting
        // the fields stretch edge-to-edge (portrait and landscape).
        .frame(maxWidth: 440)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .onAppear {
            if model == nil {
                model = AuthViewModel(service: session.api) { tokens, email in
                    if !email.isEmpty { session.rememberAccountEmail(email) }  // Apple may omit it
                    session.didSignIn(tokens)
                }
            }
            guard !appeared else { return }
            if reduceMotion {
                appeared = true
            } else {
                withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.1)) {
                    appeared = true
                }
            }
        }
    }

    private var header: some View {
        VStack(spacing: 14) {
            BrandMark(size: 84)
                .padding(22)
                .background(Brand.backdrop, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .scaleEffect(appeared ? 1 : 0.85)
                .opacity(appeared ? 1 : 0)
            VStack(spacing: 6) {
                Text("KidsChores")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                Text("Get it done. Get paid.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .opacity(appeared ? 1 : 0)
        }
    }

    @ViewBuilder
    private func form(_ model: AuthViewModel) -> some View {
        @Bindable var model = model
        VStack(spacing: 12) {
            SignInWithAppleButton(.signIn,
                                  onRequest: model.configureAppleRequest,
                                  onCompletion: model.handleApple)
                .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                .frame(height: 50)
                .disabled(model.isSubmitting)

            HStack {
                VStack { Divider() }
                Text("or").font(.caption).foregroundStyle(.secondary)
                VStack { Divider() }
            }
            .padding(.vertical, 2)

            Picker("Mode", selection: $model.mode) {
                ForEach(AuthViewModel.Mode.allCases, id: \.self) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if model.mode == .register {
                TextField("Your name", text: $model.displayName)
                    .textContentType(.name)
                    .textFieldStyle(.roundedBorder)
            }

            TextField("Email", text: $model.email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)

            SecureField("Password", text: $model.password)
                .textContentType(model.mode == .login ? .password : .newPassword)
                .textFieldStyle(.roundedBorder)

            if let error = model.errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button {
                Task { await model.submit() }
            } label: {
                Group {
                    if model.isSubmitting {
                        ProgressView()
                    } else {
                        Text(model.mode.rawValue).frame(maxWidth: .infinity)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 28)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!model.canSubmit)

            Button("I have a code") { showLink = true }
                .font(.footnote)
                .padding(.top, 2)
        }
        .sheet(isPresented: $showLink) {
            LinkTeenView(service: session.api) { tokens, email in
                if !email.isEmpty { session.rememberAccountEmail(email) }
                session.didSignIn(tokens)
            }
        }
    }
}
