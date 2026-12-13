const String kRoleStudent = 'Student';
const String kRoleEmployee = 'Employee';

/// Details collected at registration and carried to the next screens.
class SignupInfo {
  const SignupInfo({required this.email, required this.role, this.newAccount = false});

  final String email;
  final String role;

  /// True right after registering: when the profile is saved, the user
  /// goes back to Login and signs in with the new account.
  final bool newAccount;
}