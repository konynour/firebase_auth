import 'dart:developer';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth auth = FirebaseAuth.instance;

  // Get current user
  User? get currentUser => auth.currentUser;

  // Add user to Firestore
  Future<void> addUser(Map<String, dynamic> user, String uid) async {
    try {
      user['createdAt'] = FieldValue.serverTimestamp();
      user['updatedAt'] = FieldValue.serverTimestamp();
      
      await _db.collection("users").doc(uid).set(user);
      log("User added successfully with ID: $uid");
    } on FirebaseException catch (e) {
      log("Firebase error adding user: ${e.code} - ${e.message}");
      throw Exception("Failed to create user profile: ${e.message}");
    } catch (e) {
      log("Error adding user: $e");
      throw Exception("An unexpected error occurred");
    }
  }

  // Get user data from Firestore
  Future<Map<String, dynamic>?> getUser(String uid) async {
    try {
      DocumentSnapshot doc = await _db.collection("users").doc(uid).get();
      
      if (!doc.exists) {
        log("User document does not exist for UID: $uid");
        return null;
      }
      
      return doc.data() as Map<String, dynamic>?;
    } on FirebaseException catch (e) {
      log("Firebase error fetching user: ${e.code} - ${e.message}");
      return null;
    } catch (e) {
      log("Error fetching user: $e");
      return null;
    }
  }

  // Update user data
  Future<void> updateUser(String uid, Map<String, dynamic> updates) async {
    try {
      updates['updatedAt'] = FieldValue.serverTimestamp();
      await _db.collection("users").doc(uid).update(updates);
      log("User updated successfully: $uid");
    } on FirebaseException catch (e) {
      log("Firebase error updating user: ${e.code} - ${e.message}");
      throw Exception("Failed to update profile: ${e.message}");
    } catch (e) {
      log("Error updating user: $e");
      throw Exception("An unexpected error occurred");
    }
  }

  // Sign up with email and password
  Future<User?> signUp(
    String email,
    String password,
    String first,
    String last,
    String job,
  ) async {
    try {
      if (email.isEmpty || password.isEmpty || first.isEmpty || last.isEmpty || job.isEmpty) {
        throw Exception("All fields are required");
      }

      final userCredential = await auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      
      User? user = userCredential.user;
      
      if (user != null) {
        // Create user profile in Firestore
        await addUser({
          'first': first,
          'last': last,
          'job': job,
          'email': email,
        }, user.uid);
        
        // Send email verification (wrapped in try-catch)
        try {
          await user.sendEmailVerification();
          log("Verification email sent");
        } catch (emailError) {
          log("Warning: Could not send verification email: $emailError");
          // Continue anyway - user is created
        }
        
        log("User signed up: ${user.email}");
      }
      
      return user;
    } on FirebaseAuthException catch (e) {
      log("Firebase Auth error during sign-up: ${e.code} - ${e.message}");
      
      switch (e.code) {
        case 'email-already-in-use':
          throw Exception("email-already-in-use");
        case 'invalid-email':
          throw Exception("invalid-email");
        case 'weak-password':
          throw Exception("weak-password");
        case 'operation-not-allowed':
          throw Exception("Email/password accounts are not enabled");
        default:
          throw Exception(e.message ?? "Sign-up failed");
      }
    } catch (e) {
      log("Sign-up error: $e");
      // Don't rethrow if user was created successfully
      if (auth.currentUser != null) {
        log("User was created despite error");
        return auth.currentUser;
      }
      rethrow;
    }
  }

  // Sign in with email and password
  Future<User?> signIn(String email, String password) async {
    try {
      if (email.isEmpty || password.isEmpty) {
        throw Exception("Email and password are required");
      }

      final userCredential = await auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      
      log("User signed in: ${userCredential.user?.email}");
      return userCredential.user;
    } on FirebaseAuthException catch (e) {
      log("Firebase Auth error during sign-in: ${e.code} - ${e.message}");
      
      switch (e.code) {
        case 'user-not-found':
          throw Exception("user-not-found");
        case 'wrong-password':
          throw Exception("wrong-password");
        case 'invalid-email':
          throw Exception("invalid-email");
        case 'user-disabled':
          throw Exception("user-disabled");
        case 'too-many-requests':
          throw Exception("too-many-requests");
        default:
          throw Exception(e.message ?? "Sign-in failed");
      }
    } catch (e) {
      log("Sign-in error: $e");
      rethrow;
    }
  }

  // Sign out
  Future<void> signOut() async {
    try {
      await auth.signOut();
      log("User signed out successfully");
    } catch (e) {
      log("Error signing out: $e");
      throw Exception("Failed to sign out");
    }
  }

  // Send password reset email
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await auth.sendPasswordResetEmail(email: email);
      log("Password reset email sent to: $email");
    } on FirebaseAuthException catch (e) {
      log("Error sending password reset email: ${e.code} - ${e.message}");
      
      switch (e.code) {
        case 'user-not-found':
          throw Exception("user-not-found");
        case 'invalid-email':
          throw Exception("invalid-email");
        default:
          throw Exception(e.message ?? "Failed to send reset email");
      }
    } catch (e) {
      log("Error sending password reset email: $e");
      rethrow;
    }
  }

  // Re-authenticate user
  Future<void> reauthenticateUser(String password) async {
    try {
      final user = auth.currentUser;
      if (user == null || user.email == null) {
        throw Exception("No user currently signed in");
      }

      final credential = EmailAuthProvider.credential(
        email: user.email!,
        password: password,
      );

      await user.reauthenticateWithCredential(credential);
      log("User re-authenticated successfully");
    } on FirebaseAuthException catch (e) {
      log("Re-authentication error: ${e.code} - ${e.message}");
      throw Exception("Re-authentication failed: ${e.message}");
    }
  }

  // Change password
  Future<void> changePassword(String currentPassword, String newPassword) async {
    try {
      await reauthenticateUser(currentPassword);
      await auth.currentUser?.updatePassword(newPassword);
      log("Password updated successfully");
    } on FirebaseAuthException catch (e) {
      log("Error changing password: ${e.code} - ${e.message}");
      throw Exception(e.message ?? "Failed to change password");
    }
  }

  // Check if email is verified
  Future<bool> isEmailVerified() async {
    await auth.currentUser?.reload();
    return auth.currentUser?.emailVerified ?? false;
  }

  // Resend verification email
  Future<void> resendVerificationEmail() async {
    try {
      await auth.currentUser?.sendEmailVerification();
      log("Verification email sent");
    } on FirebaseAuthException catch (e) {
      log("Error sending verification email: ${e.code} - ${e.message}");
      throw Exception(e.message ?? "Failed to send verification email");
    }
  }

  // Auth state changes stream
  Stream<User?> get authStateChanges => auth.authStateChanges();
}

// User Model
class UserModel {
  final String first;
  final String last;
  final String job;
  final String email;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  UserModel({
    required this.first,
    required this.last,
    required this.job,
    required this.email,
    this.createdAt,
    this.updatedAt,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      first: json["first"] ?? "",
      last: json["last"] ?? "",
      job: json["job"] ?? "",
      email: json["email"] ?? "",
      createdAt: json["createdAt"] != null 
          ? (json["createdAt"] as Timestamp).toDate() 
          : null,
      updatedAt: json["updatedAt"] != null 
          ? (json["updatedAt"] as Timestamp).toDate() 
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      "first": first,
      "last": last,
      "job": job,
      "email": email,
      "createdAt": createdAt != null 
          ? Timestamp.fromDate(createdAt!) 
          : FieldValue.serverTimestamp(),
      "updatedAt": updatedAt != null 
          ? Timestamp.fromDate(updatedAt!) 
          : FieldValue.serverTimestamp(),
    };
  }

  String get fullName => "$first $last";

  UserModel copyWith({
    String? first,
    String? last,
    String? job,
    String? email,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return UserModel(
      first: first ?? this.first,
      last: last ?? this.last,
      job: job ?? this.job,
      email: email ?? this.email,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}