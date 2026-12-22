//
//  FirebaseVM.swift
//  TechMap
//
//  Created by Joel Grayson on 6/26/25.
//

import SwiftUI
import FirebaseCore
import FirebaseAuth
import GoogleSignIn
import GoogleSignInSwift
import FirebaseFirestore

// for Continue with Apple
import CryptoKit
import AuthenticationServices

enum SignInState {
    case notSignedIn
    case anonymouslySignedIn
    case signedIn
}

@MainActor
@Observable
class FirebaseVM { //handles auth and firestore
    // Auth
    var isSignedIn: SignInState = .notSignedIn
    var errorMessage: String?
    
    var email: String?
    var name: String?
    var photoURL: URL?
    var uid: String?
    
    private var currentNonce: String?
    private var authListener: AuthStateDidChangeListenerHandle?
    
    // Auth Functions
    func signInAnonymously() async {
        do {
            let result = try await Auth.auth().signInAnonymously()
            let uid = result.user.uid
            print("Signed in with UID", uid)
            self.uid = uid
            self.isSignedIn = .anonymouslySignedIn
        } catch {
            print("Could not sign in anonymously")
            print(error.localizedDescription)
        }
    }
    
    func signInWithGoogle() async -> Bool {
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            errorMessage = "Google sign in is not configured"
            return false
        }
        let config = GIDConfiguration(clientID: clientID)
        GIDSignIn.sharedInstance.configuration = config
        
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = windowScene.windows.first,
              let rootViewController = window.rootViewController else {
            print("Could not get root view controller")
            errorMessage = "Could not get root view controller"
            return false
        }
        
        do {
            // Get google credential
            let userAuthentication = try await GIDSignIn.sharedInstance.signIn(withPresenting: rootViewController)
            let user = userAuthentication.user
            guard let idToken = user.idToken else {
                print("ERROR! Could not get token")
                return false
            }
            let accessToken = user.accessToken
            let credential = GoogleAuthProvider.credential(withIDToken: idToken.tokenString, accessToken: accessToken.tokenString)
            
            
            try await signInAndLinkIfNecessary(credential: credential)
            
            isSignedIn = .signedIn
            errorMessage = nil //no error
            return true
        } catch {
            print(error.localizedDescription)
            errorMessage = error.localizedDescription
            return false
        }
    }
    
    // Two Continue with Apple functions
    func handleSignInWithAppleRequest(_ request: ASAuthorizationAppleIDRequest) {
        request.requestedScopes = [.fullName, .email]
        let nonce = randomNonceString()
        currentNonce = nonce
        request.nonce = sha256(nonce)
    }
    
    func handleSignInWithAppleCompletion(_ result: Result<ASAuthorization, Error>) {
        if case .failure(let failure) = result {
            errorMessage = failure.localizedDescription
            return
        }
        if case .success(let authorization) = result {
            if let appleIDCredential = authorization.credential as? ASAuthorizationAppleIDCredential {
                guard let nonce = currentNonce else {
                    errorMessage = "Could not sign in with Apple. Please try again."
                    return
                }
                guard let appleIDToken = appleIDCredential.identityToken else {
                    print("Unable to fetch identify token.")
                    return
                }
                guard let idTokenString = String(data: appleIDToken, encoding: .utf8) else {
                    print("Unable to serialise token string from data: \(appleIDToken.debugDescription)")
                    return
                }
                let credential = OAuthProvider.credential(providerID: .apple, idToken: idTokenString, rawNonce: nonce)
                
                Task {
                    do {
                        try await signInAndLinkIfNecessary(credential: credential)
                        
                        isSignedIn = .signedIn
                        errorMessage = nil
                    } catch {
                        print("Error authenticating: \(error.localizedDescription)")
                        errorMessage = error.localizedDescription
                    }
                }
            }
        }
    }
    
    func signInAndLinkIfNecessary(credential: AuthCredential) async throws {
        guard let anonymousUser = Auth.auth().currentUser, anonymousUser.isAnonymous else {
            // No current user or user is not anonymous - sign in directly
            let result = try await Auth.auth().signIn(with: credential)
            setPropertiesFrom(user: result.user)
            return
        }
        
        do {
            // Turn the anonymous account into a permanent one. The uid stays the same, so the checks do too.
            let result = try await anonymousUser.link(with: credential)
            setPropertiesFrom(user: result.user)
        } catch {
            // Linking fails when this Google/Apple account already has a TechMap account, so sign into that one instead.
            // An Apple credential can only be used once, so Firebase provides a fresh one in the error.
            print("Linking failed, signing in directly: \(error.localizedDescription)")
            let updatedCredential = (error as NSError).userInfo[AuthErrorUserInfoUpdatedCredentialKey] as? AuthCredential
            
            // The Firestore rules only let a user read their own checks, so these have to be fetched before switching accounts.
            let anonymousChecks = await fetchChecks(userId: anonymousUser.uid)
            let result = try await Auth.auth().signIn(with: updatedCredential ?? credential)
            setPropertiesFrom(user: result.user)
            await copyChecks(anonymousChecks, to: result.user.uid)
        }
    }
    
    func setPropertiesFrom(user: User) {
        self.email = user.email
        self.name = user.displayName
        self.photoURL = user.photoURL
        self.uid = user.uid
    }
    
    func signOut() {
        do {
            try Auth.auth().signOut()
            reset()
        } catch {
            print(error)
            errorMessage = error.localizedDescription
        }
    }
    
    func checkAuthState() {
        guard authListener == nil else { return } //onAppear can run more than once
        authListener = Auth.auth().addStateDidChangeListener { auth, user in
            DispatchQueue.main.async {
                if let user = user {
                    print("Signed in with user with email \(user.email ?? "undefined") and uid \(user.uid)")
                    self.setPropertiesFrom(user: user)
                    if user.isAnonymous {
                        self.isSignedIn = .anonymouslySignedIn
                    } else {
                        self.isSignedIn = .signedIn
                    }
                } else {
                    print("Signing in anonymously")
                    Task {
                        await self.signInAnonymously()
                    }
                }
            }
        }
    }
    
    func reset() {
        isSignedIn = .notSignedIn
        errorMessage = nil
        email = nil
        name = nil
        photoURL = nil
        uid = nil
    }
    
    private func fetchChecks(userId: String) async -> [Check] {
        do {
            let snapshot = try await Firestore.firestore().collection("checkmarks")
                .whereField("userId", isEqualTo: userId)
                .getDocuments()
            return snapshot.documents.compactMap { try? $0.data(as: Check.self) }
        } catch {
            print("Error fetching checks: \(error.localizedDescription)")
            return []
        }
    }
    
    /// Adds the checks to the account, skipping companies the account has already checked
    private func copyChecks(_ checks: [Check], to userId: String) async {
        guard !checks.isEmpty else { return }
        let alreadyChecked = Set(await fetchChecks(userId: userId).map(\.companyId))
        
        for check in checks where !alreadyChecked.contains(check.companyId) {
            let newCheck = Check(companyId: check.companyId, userId: userId, createdAt: check.createdAt, device: check.device)
            do {
                try Firestore.firestore().collection("checkmarks").addDocument(from: newCheck)
            } catch {
                print("Error copying check for company \(check.companyId): \(error.localizedDescription)")
            }
        }
    }
    
    func deleteAccount() async throws {
        guard let currentUser = Auth.auth().currentUser else { throw DeleteAccountError.noCurrentUser }
        let currentUserId = currentUser.uid
        
        // Firebase refuses to delete an account that hasn't signed in recently (5 min). Check first so the checkmarks aren't deleted while the account stays.
        if let lastSignIn = currentUser.metadata.lastSignInDate, Date.now.timeIntervalSince(lastSignIn) > 4 * 60 {
            throw DeleteAccountError.requiresRecentSignIn
        }
        
        // Delete checkmarks associated with the account
        do {
            let db = Firestore.firestore()
            let snapshot = try await db.collection("checkmarks")
                .whereField("userId", isEqualTo: currentUserId)
                .getDocuments()
            
            let batch = db.batch()
            for document in snapshot.documents {
                batch.deleteDocument(document.reference)
            }
            try await batch.commit()
        } catch {
            throw DeleteAccountError.failedToDeleteCheckmarks
        }
        
        // Delete the account itself
        do {
            try await currentUser.delete()
        } catch {
            throw DeleteAccountError.failedToDeleteUser
        }
        
        reset()
    }
    
    enum DeleteAccountError: Error {
        case noCurrentUser
        case requiresRecentSignIn
        case failedToDeleteCheckmarks
        case failedToDeleteUser
    }
    
    
    // Checks functions
    func addCheck(companyId: String?) {
        guard let uid = uid else {
            print("A user is required to add a check")
            return
        }
        guard let companyId else {
            print("companyId undefined. Ignoring add action.")
            return
        }
        
        let db = Firestore.firestore()
        let check = Check(companyId: companyId, userId: uid, createdAt: .now, device: Constants.deviceTypeMobile)
        
        do {
            try db
                .collection("checkmarks")
                .addDocument(from: check)
        } catch {
            print("Failed to add checkmarks: \(error)")
        }
    }
    
    func deleteCheck(companyId: String?) {
        guard let uid = uid else {
            print("A user is required to delete a check")
            return
        }
        guard let companyId else {
            print("companyId undefined. Ignoring delete action.")
            return
        }
        
        // Copied from ChatGPT
        let db = Firestore.firestore()
        db
            .collection("checkmarks")
            .whereField("userId", isEqualTo: uid)
            .whereField("companyId", isEqualTo: companyId)
            .getDocuments { snapshot, error in
                guard let docs = snapshot?.documents else { return }
                for doc in docs {
                    doc.reference.delete() { error in
                        if let error {
                            print("Could not delete checkmark with companyId \(companyId): \(error.localizedDescription)")
                        }
                    }
                }
            }
    }
}

