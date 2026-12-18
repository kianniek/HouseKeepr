import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../cubits/user_cubit.dart';
import '../firebase_options.dart';
import '../services/household_service.dart';
import '../services/theme_controller.dart';
import '../ui/features/auth/login_page.dart';
import '../ui/features/households/pages/household_create_page.dart';
import 'household_app.dart';
import 'stage_loading_scaffold.dart';

class AppRoot extends StatefulWidget {
  const AppRoot({super.key, this.initializationError});
  final Object? initializationError;

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  User? user;
  String? householdId;
  bool checkingHousehold = false;
  Object? householdLoadError;
  int _signInGeneration = 0;
  StreamSubscription<User?>? authSub;
  Object? initError0;
  bool authListenerAttached = false;
  final _stageController = StageProgressController();

  @override
  void initState() {
    super.initState();
    initError0 = widget.initializationError;
    if (initError0 == null) {
      attachAuthListener();
    }
  }

  @override
  void dispose() {
    authSub?.cancel();
    _stageController.dispose();
    super.dispose();
  }

  // Consolidated initialization logic
  Future<void> retryInitialization() async {
    Object? initError;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
    } catch (e) {
      initError = e;
    }

    if (!mounted) return;
    setState(() {
      initError0 = initError;
    });

    if (initError == null && !authListenerAttached) {
      attachAuthListener();
    }
  }

  void attachAuthListener() {
    if (authListenerAttached) return;
    authListenerAttached = true;
    authSub = FirebaseAuth.instance.authStateChanges().listen((firebaseUser) {
      unawaited(ThemeController.instance.setUserId(firebaseUser?.uid));
      if (!mounted) return;
      if (firebaseUser == null) {
        _signInGeneration++;
        setState(() {
          user = null;
          householdId = null;
          checkingHousehold = false;
          householdLoadError = null;
        });
      } else if (user?.uid != firebaseUser.uid) {
        onSignedIn(firebaseUser);
      }
    });
  }

  void onSignedIn(User user) async {
    final gen = ++_signInGeneration;
    _stageController.start();
    _stageController.log.clear();
    if (!mounted) return;
    setState(() {
      this.user = user;
      checkingHousehold = true;
      householdLoadError = null;
      _stageController.stageLabel = 'Saving user profile...';
    });
    _stageController.addLog(
      'Saving user profile for user ${user.uid} (${user.email})',
    );
    try {
      final userDocRef = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid);
      final existingSnap = await userDocRef.get();
      if (!mounted || gen != _signInGeneration) return;
      final existingData = existingSnap.data();
      final storedDisplayName = (existingData?['displayName'] as String?)
          ?.trim();
      final effectiveDisplayName =
          (storedDisplayName != null && storedDisplayName.isNotEmpty)
          ? storedDisplayName
          : user.displayName;

      if (storedDisplayName != null &&
          storedDisplayName.isNotEmpty &&
          user.displayName != storedDisplayName) {
        await user.updateDisplayName(storedDisplayName);
        await user.reload();
        if (!mounted || gen != _signInGeneration) return;
        final refreshed = FirebaseAuth.instance.currentUser;
        if (refreshed != null) {
          this.user = refreshed;
          try {
            context.read<UserCubit?>()?.setUser(refreshed);
          } catch (_) {}
        }
      }

      await userDocRef.set({
        'displayName': effectiveDisplayName,
        'email': user.email,
        'photoURL': user.photoURL,
      }, SetOptions(merge: true));
      if (!mounted || gen != _signInGeneration) return;

      final hs = HouseholdService(FirebaseFirestore.instance);
      if (checkingHousehold) {
        _stageController.setStage('Fetching household membership...');
      }
      final hid = await hs.findHouseholdForUser(user.uid);
      if (!mounted || gen != _signInGeneration) return;
      setState(() {
        householdId = hid;
        checkingHousehold = false;
        householdLoadError = null;
        _stageController.stop();
      });
    } catch (e) {
      debugPrint('Sign-in processing failed: $e');
      if (!mounted || gen != _signInGeneration) return;
      setState(() {
        checkingHousehold = false;
        householdLoadError = e;
        _stageController.stop();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final effectiveInitError = initError0;
    if (effectiveInitError != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Initialization Error')),
        body: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('The app failed to initialize Firebase.'),
              const SizedBox(height: 8),
              Text(effectiveInitError.toString()),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: retryInitialization,
                child: const Text('Retry initialization'),
              ),
            ],
          ),
        ),
      );
    }

    if (user == null) {
      return LoginPage(
        auth: FirebaseAuth.instance,
        googleSignIn: GoogleSignIn(),
        onSignedIn: onSignedIn,
      );
    }

    if (checkingHousehold) {
      return StageLoadingScaffold(
        controller: _stageController,
        detailsTitle: 'Household loading details',
      );
    }

    if (householdLoadError != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Connection Error')),
        body: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Could not load your household. Please check your connection and try again.',
              ),
              const SizedBox(height: 8),
              Text(householdLoadError.toString()),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => onSignedIn(user!),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (householdId == null) {
      return HouseholdCreatePage(
        user: user!,
        onCreated: (id) => setState(() => householdId = id),
      );
    }

    return BlocProvider(
      create: (_) => UserCubit(user),
      child: HouseholdApp(user: user!, householdId: householdId!),
    );
  }
}
