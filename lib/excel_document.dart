import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:excel/excel.dart';
import 'admin_log.dart';

class ClassesUpload extends StatefulWidget {
  const ClassesUpload({Key? key}) : super(key: key);

  @override
  _ClassesUploadState createState() => _ClassesUploadState();
}

class _ClassesUploadState extends State<ClassesUpload> {
  String? _filePath;
  String? _fileName;
  String? _errorMessage;

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
    );
    if (result != null && result.files.single.path != null) {
      setState(() {
        _filePath = result.files.single.path;
        _fileName = result.files.single.name.split('.').first;
        _errorMessage = null;
      });
    } else {
      setState(() {
        _errorMessage = 'No file selected';
      });
    }
  }

  Future<void> _uploadFile() async {
    if (_filePath == null || _fileName == null) {
      setState(() {
        _errorMessage = 'Please choose a file';
      });
      return;
    }

    try {
      await _exportData(_filePath!, _fileName!);
      setState(() {
        _errorMessage = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Users successfully loaded')),
      );
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const AdminLogPage()),
        (Route<dynamic> route) => false,
      );
    } catch (e) {
      setState(() {
        _errorMessage = 'Error uploading file: $e';
      });
    }
  }

  Future<void> _exportData(String filePath, String fileName) async {
    final mainDocRef =
        FirebaseFirestore.instance.collection('classes').doc(fileName);
    final bytes = File(filePath).readAsBytesSync();
    final excel = Excel.decodeBytes(bytes);
    final sheet = excel.tables.keys.first;
    if (sheet != null) {
      final rows = excel.tables[sheet]?.rows;
      Map<String, dynamic> studentEntries = {};
      if (rows != null) {
        for (int i = 1; i < rows.length; i++) {
          String? rollNumber = rows[i][2]?.value?.toString().trim();
          String? studentName = rows[i][3]?.value?.toString().trim();
          String? digitalId = rows[i][1]?.value?.toString().trim();
          String? emailId = rows[i][4]?.value?.toString().trim();

          if (rollNumber != null && studentName != null) {
            final subcollectionDocRef =
                mainDocRef.collection(rollNumber).doc('info');
            final docSnapshot = await subcollectionDocRef.get();

            if (!docSnapshot.exists) {
              studentEntries['$i'] = [rollNumber, studentName];
              await subcollectionDocRef.set({'name': studentName});
            } else {
              // Check if 'Digital ID' and 'Email' exist inside 'info' subcollection
              Map<String, dynamic>? data = docSnapshot.data();
              bool hasDigitalID = data?.containsKey('Digital ID') ?? false;
              bool hasEmail = data?.containsKey('Email') ?? false;

              // If either is missing, update the document
              if (!hasDigitalID || !hasEmail) {
                Map<String, dynamic> updateData = {};
                if (!hasDigitalID && digitalId != null) {
                  updateData['Digital ID'] = digitalId;
                }
                if (!hasEmail && emailId != null) {
                  updateData['Email'] = emailId;
                }
                await subcollectionDocRef.set(
                    updateData, SetOptions(merge: true));
              }
            }
          }
        }
        await mainDocRef.set(studentEntries, SetOptions(merge: true));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Upload Classes Data'),
        centerTitle: true,
        backgroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      backgroundColor: Color.fromARGB(255, 106, 141, 227),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 8,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Column(
                children: [
                  Text(
                    _fileName != null
                        ? 'Selected: $_fileName'
                        : 'No file selected',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w500),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  _buildButton('Choose File', Icons.upload_file, _pickFile),
                  const SizedBox(height: 20),
                  _buildButton('Upload', Icons.check_circle, _uploadFile),
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 20),
                    Text(
                      _errorMessage!,
                      style: const TextStyle(
                          color: Colors.red, fontWeight: FontWeight.bold),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildButton(String text, IconData icon, VoidCallback onPressed) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        icon: Icon(icon, size: 22),
        label: Text(text),
        onPressed: onPressed,
      ),
    );
  }
}
