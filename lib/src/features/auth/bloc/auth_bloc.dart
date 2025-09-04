import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

part 'auth_event.dart';
part 'auth_state.dart';

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  final FirebaseAuth _firebaseAuth;
  final FirebaseFirestore _firestore;

  AuthBloc({
    FirebaseAuth? firebaseAuth,
    FirebaseFirestore? firestore,
  })  : _firebaseAuth = firebaseAuth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance,
        super(AuthInitial()) {
    on<AuthCheckRequested>(_onAuthCheckRequested);
    on<AuthSignInRequested>(_onAuthSignInRequested);
    on<AuthSignUpRequested>(_onAuthSignUpRequested);
    on<AuthSignOutRequested>(_onAuthSignOutRequested);
  }

  void _onAuthCheckRequested(
    AuthCheckRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    
    final user = _firebaseAuth.currentUser;
    if (user != null) {
      if (!user.emailVerified) {
        emit(AuthUnauthenticated(message: 'Please verify your email first!'));
        await _firebaseAuth.signOut();
        return;
      }

      try {
        final userDoc = await _firestore.collection('users').doc(user.uid).get();
        
        if (userDoc.exists) {
          final weight = userDoc.data()?['weight'];
          if (weight == null || weight == '0') {
            emit(AuthNeedsProfile(user: user));
          } else {
            emit(AuthAuthenticated(user: user));
          }
        } else {
          emit(AuthNeedsProfile(user: user));
        }
      } catch (e) {
        emit(AuthError(message: e.toString()));
      }
    } else {
      emit(AuthUnauthenticated());
    }
  }

  void _onAuthSignInRequested(
    AuthSignInRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    
    try {
      await _firebaseAuth.signInWithEmailAndPassword(
        email: event.email,
        password: event.password,
      );
      
      add(AuthCheckRequested());
    } catch (e) {
      emit(AuthError(message: 'Failed to sign in: ${e.toString()}'));
    }
  }

  void _onAuthSignUpRequested(
    AuthSignUpRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    
    try {
      final credential = await _firebaseAuth.createUserWithEmailAndPassword(
        email: event.email,
        password: event.password,
      );
      
      if (credential.user != null) {
        await credential.user!.sendEmailVerification();
        emit(AuthUnauthenticated(
          message: 'Please check your email and verify your account before signing in.',
        ));
      }
    } catch (e) {
      emit(AuthError(message: 'Failed to sign up: ${e.toString()}'));
    }
  }

  void _onAuthSignOutRequested(
    AuthSignOutRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    
    try {
      await _firebaseAuth.signOut();
      emit(AuthUnauthenticated());
    } catch (e) {
      emit(AuthError(message: 'Failed to sign out: ${e.toString()}'));
    }
  }
}