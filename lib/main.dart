import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:attendance/upload_users.dart';
import 'package:attendance/home_screen.dart';
import 'package:attendance/wrapper.dart';
import 'package:attendance/reset_password_success.dart';
import 'package:attendance/faculty_profile.dart';
import 'package:attendance/student_log.dart';
import 'package:attendance/attendance.dart';
import 'package:attendance/admin_log.dart';
import 'package:attendance/excel_document.dart';
import 'package:attendance/splash_screen.dart'; // Import the splash screen
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:attendance/adminreport.dart';
import 'package:attendance/report.dart';

import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp();

  // Remove the native splash screen
  FlutterNativeSplash.remove();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: SplashScreen(), // Set Wrapper as the home screen
      routes: {
        '/reset_password_success': (context) => ResetPasswordSuccessScreen(),
        '/quotes1': (context) => TeacherProfile(),
        '/quotes2': (context) => const HomeScreen(),
        '/quotes3': (context) => const Attendance(),
        '/quotes4': (context) => const StudentLog(),
        '/admin_log': (context) => const AdminLogPage(),
        '/classes_upload': (context) => const ClassesUpload(),
        '/admin_report': (context) => Adminreport(), // Add ClassesUpload route
      },
    );
  }
}
