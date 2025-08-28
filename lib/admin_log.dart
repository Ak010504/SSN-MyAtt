import 'package:attendance/excel_document.dart';
import 'package:attendance/update_sem_details.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:attendance/auth/login_screen.dart';
import 'package:attendance/upload_users_page.dart';
import 'package:attendance/adminreport.dart';
import 'package:attendance/update_sem_details.dart';

class AdminLogPage extends StatelessWidget {
  const AdminLogPage({Key? key}) : super(key: key);

  Future<void> _logout(BuildContext context) async {
    await FirebaseAuth.instance.signOut();
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const LoginScreen()),
      (Route<dynamic> route) => false,
    );
  }

  void _goToUploadUsersPage(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const UploadUsersPage()),
    );
  }

  void _goToUploadClassesAttendance(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const ClassesUpload()),
    );
  }

  void _goToAdminReport(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => Adminreport()),
    );
  }

  void _goToUpdateSem(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => UpdateSemDetailsPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Dashboard',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      backgroundColor: Color.fromARGB(255, 106, 141, 227),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const Text(
              'Welcome, Admin!',
              style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 30),
            _buildButton(
              context,
              'Add Users from Excel',
              Icons.person_add,
              () => _goToUploadUsersPage(context),
            ),
            const SizedBox(height: 20),
            _buildButton(
              context,
              'Add Classes from Excel',
              Icons.class_,
              () => _goToUploadClassesAttendance(context),
            ),
            const SizedBox(height: 20),
            _buildButton(
              context,
              'Report',
              Icons.person_add,
              () => _goToAdminReport(context),
            ),
            const SizedBox(height: 30),
            _buildButton(
              context,
              'Update Sem Details',
              Icons.person_add,
              () => _goToUpdateSem(context),
            ),
            const SizedBox(height: 30),
            _buildButton(
              context,
              'Log Out',
              Icons.logout,
              () => _logout(context),
              isDestructive: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildButton(
    BuildContext context,
    String text,
    IconData icon,
    VoidCallback onPressed, {
    bool isDestructive = false,
  }) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          backgroundColor: isDestructive ? Colors.redAccent : Colors.white,
          foregroundColor: Colors.black,
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        icon: Icon(icon, size: 22),
        label: Text(text),
        onPressed: onPressed, // Now it correctly takes a VoidCallback
      ),
    );
  }
}
