import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:flutter/services.dart' show rootBundle;
import 'dart:io';

import 'package:permission_handler/permission_handler.dart';

class FacultyReport extends StatefulWidget {
  final String facultyName; // Add facultyName parameter

  FacultyReport({required this.facultyName});

  @override
  _FacultyReportState createState() => _FacultyReportState();
}

class _FacultyReportState extends State<FacultyReport> {
  List<String> classedSubjects = [];
  Map<String, Map<String, dynamic>> attendanceData = {};
  bool isLoading = false;

  String selectedClassedSubject = '';
  String selectedSetting = 'None'; // Default to 'None'
  double percentageThreshold = 0.0;
  DateTimeRange? selectedDateRange;
  DateFormat format = DateFormat('dd-MM-yyyy');
  String currentDate = DateFormat('dd-MM-yyyy').format(DateTime.now());
  String? firstTwoDigitsOfYear;

  @override
  void initState() {
    super.initState();
    _fetchFacultyDetails();
  }

  Future<void> _fetchFacultyDetails() async {
    setState(() {
      isLoading = true;
    });

    try {
      String userId = FirebaseAuth.instance.currentUser!.uid;
      DocumentSnapshot<Map<String, dynamic>> facultySnapshot =
          await FirebaseFirestore.instance
              .collection('users')
              .doc(userId)
              .get();

      if (facultySnapshot.exists) {
        List<dynamic> classedSubjectsList = facultySnapshot.get('subjects');
        Set<String> fetchedSubjects = {};

        if (classedSubjectsList.isNotEmpty) {
          // ✅ Fetch all semester references from 'sem_ref'
          QuerySnapshot<Map<String, dynamic>> semRefSnapshot =
              await FirebaseFirestore.instance.collection('sem_ref').get();

          Map<String, String> semMapping =
              {}; // Store {firstFourChars -> Sem} mapping

          // Extract 'Sem' field from each document in 'sem_ref'
          for (var doc in semRefSnapshot.docs) {
            final Map<String, dynamic> data = doc.data();
            String semValue = data['Sem']?.toString() ?? ''; // Get 'Sem' value
            semMapping[doc.id] = semValue; // Store the mapping
          }

          await Future.wait(classedSubjectsList.map((subject) async {
            if (subject is! String) return; // Skip invalid values

            List<String> parts = subject.split(' ');
            String lastWord = parts.isNotEmpty ? parts.last : '';

            if (lastWord.length < 5)
              return; // Ensure it's long enough for processing

            String firstFourChars =
                lastWord.substring(0, 4); // Extract first four characters
            String lastChar =
                lastWord[lastWord.length - 1]; // Extract last character

            print(
                "📌 Extracted: $lastWord → First 4: $firstFourChars, Last: $lastChar");

            // ✅ Check if 'firstFourChars' exists in semMapping and compare with lastChar
            if (semMapping.containsKey(firstFourChars) &&
                semMapping[firstFourChars] == lastChar) {
              // ✅ Keep full section name for lookup, remove last char only for dropdown
              String modifiedSubject = subject.substring(0, subject.length - 1);
              fetchedSubjects.add(modifiedSubject);
              print("✅ Added to dropdown: $modifiedSubject");
            } else {
              print("❌ Skipped: $subject (Mismatch)");
            }
          }));

          if (mounted) {
            setState(() {
              classedSubjects = fetchedSubjects.toList();
              selectedClassedSubject =
                  classedSubjects.isNotEmpty ? classedSubjects[0] : '';
            });

            await _fetchAttendanceData(); // Fetch data using the full section name
          }
        } else {
          print('⚠️ No subjects found for faculty.');
        }
      } else {
        print('⚠️ Faculty document for $userId does not exist.');
      }
    } catch (error) {
      print('❌ Error fetching faculty details: $error');
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  Future<void> _fetchAttendanceData() async {
    setState(() {
      isLoading = true;
      attendanceData.clear();
    });

    try {
      if (selectedClassedSubject.isNotEmpty) {
        List<String> parts = selectedClassedSubject.split(' ');
        String section =
            parts.removeLast(); // Extract section (FULL NAME for lookup)

        String selectedsubject = parts.join(' ');

        print("Fetching data for Section: $section, Subject: $selectedsubject");

        DocumentSnapshot<Map<String, dynamic>> classSnapshot =
            await FirebaseFirestore.instance
                .collection('classes')
                .doc(section)
                .get();

        if (classSnapshot.exists) {
          print("✅ Class document found!");

          final classData = classSnapshot.data();
          if (classData == null || classData.isEmpty) {
            print("⚠️ No student data found in class snapshot!");
            setState(() {
              isLoading = false;
            });
            return;
          }

          var sortedEntries = classData.entries.toList()
            ..sort((a, b) {
              String regNoA = a.value[0];
              String regNoB = b.value[0];
              return _compareLastThreeDigits(regNoA, regNoB);
            });

          print("✅ Total students found: ${sortedEntries.length}");

          List<Future<void>> futures = [];
          for (var studentEntry in sortedEntries) {
            String regNo = studentEntry.value[0];
            String name = studentEntry.value[1];

            print("📌 Processing student: $name ($regNo)");

            futures.add(_processStudentAttendance(
                section, regNo, name, selectedsubject));
          }

          await Future.wait(futures);
        } else {
          print("⚠️ Class document does not exist in Firestore!");
        }
      }

      if (mounted) {
        setState(() {});
      }
    } catch (error) {
      print('❌ Error fetching attendance data: $error');
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  Future<void> _processStudentAttendance(
      String section, String regNo, String name, String selectedsubject) async {
    print("Inside _processStudentAttendance for: $name ($regNo)");

    attendanceData.putIfAbsent(
        regNo, () => {'name': name, 'totalClasses': 0, 'presentClasses': 0});

    QuerySnapshot<Map<String, dynamic>> studentSubcollectionSnapshot =
        await FirebaseFirestore.instance
            .collection('classes')
            .doc(section)
            .collection(regNo)
            .get();

    if (studentSubcollectionSnapshot.docs.isEmpty) {
      print("⚠️ No attendance records found for student: $name ($regNo)");
      return;
    }

    for (QueryDocumentSnapshot<Map<String, dynamic>> subjectSnapshot
        in studentSubcollectionSnapshot.docs) {
      String subject = subjectSnapshot.id;
      Map<String, dynamic> subjectData = subjectSnapshot.data();

      print("Processing subject: $subject for student: $name ($regNo)");

      if (subject == selectedsubject) {
        int totalClasses = 0;
        int presentCount = 0;

        subjectData.forEach((key, value) {
          if (key != 'percentage' && key != 'totalClasses' && key != 'Sem') {
            totalClasses++;
            if (value == 'p') {
              presentCount++;
            }
          }
        });

        if (totalClasses > 0) {
          double percentage = (presentCount / totalClasses) * 100.0;
          attendanceData[regNo]!['percentage'] = percentage;
          attendanceData[regNo]!['totalClasses'] = totalClasses;
          attendanceData[regNo]!['presentClasses'] = presentCount;

          print(
              "✅ Processed: $name ($regNo) - Total: $totalClasses, Present: $presentCount, Percentage: ${attendanceData[regNo]!['percentage']}%");
        }
      }
    }
  }

  Future<void> _fetchAttendanceDataWithinDateRange() async {
    setState(() {
      isLoading = true;
    });

    try {
      if (selectedClassedSubject.isNotEmpty && selectedDateRange != null) {
        List<String> parts = selectedClassedSubject.split(' ');
        String section = parts.removeLast();

        String selectedsubject = parts.join(' ');

        print(
            "Fetching attendance for Section: $section, Subject: $selectedsubject");
        print(
            "Selected Date Range: ${selectedDateRange!.start} to ${selectedDateRange!.end}");

        DocumentSnapshot<Map<String, dynamic>> classSnapshot =
            await FirebaseFirestore.instance
                .collection('classes')
                .doc(section)
                .get();

        if (classSnapshot.exists) {
          attendanceData.clear(); // ✅ Clear previous data to avoid duplicates

          var sortedEntries = classSnapshot.data()!.entries.toList()
            ..sort((a, b) {
              String regNoA = a.value[0];
              String regNoB = b.value[0];
              return _compareLastThreeDigits(regNoA, regNoB);
            });

          print("Total students found: ${sortedEntries.length}");

          List<Future<void>> futures = [];
          for (var studentEntry in sortedEntries) {
            String regNo = studentEntry.value[0];
            String name = studentEntry.value[1];

            print("Processing student: $name ($regNo)");
            futures.add(_processStudentAttendanceWithinDateRange(
                section, regNo, name, selectedsubject));
          }

          await Future.wait(futures);
        } else {
          print("⚠️ Class document does not exist in Firestore!");
        }
      } else {
        print(
            "⚠️ Invalid selection: selectedClassedSubject or selectedDateRange is null");
      }

      if (mounted) {
        setState(() {});
      }
    } catch (error) {
      print('❌ Error fetching attendance data within date range: $error');
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  Future<void> _processStudentAttendanceWithinDateRange(
      String section, String regNo, String name, String selectedsubject) async {
    print(
        "Inside _processStudentAttendanceWithinDateRange for: $name ($regNo)");

    attendanceData.putIfAbsent(
        regNo, () => {'name': name, 'totalClasses': 0, 'presentClasses': 0});

    QuerySnapshot<Map<String, dynamic>> studentSubcollectionSnapshot =
        await FirebaseFirestore.instance
            .collection('classes')
            .doc(section)
            .collection(regNo)
            .get();

    if (studentSubcollectionSnapshot.docs.isEmpty) {
      print("⚠️ No attendance records found for student: $name ($regNo)");
      return;
    }

    for (QueryDocumentSnapshot<Map<String, dynamic>> subjectSnapshot
        in studentSubcollectionSnapshot.docs) {
      String subject = subjectSnapshot.id;
      Map<String, dynamic> subjectData = subjectSnapshot.data();

      if (subject.trim().toLowerCase() ==
          selectedsubject.trim().toLowerCase()) {
        int totalClasses = 0;
        int presentCount = 0;

        subjectData.forEach((key, value) {
          if (key != 'percentage' && key != 'totalClasses' && key != 'Sem') {
            try {
              DateTime classDate = format.parse(key.split(' ')[0]);

              print(
                  "Checking date: $classDate against range: ${selectedDateRange!.start} to ${selectedDateRange!.end}");

              if (classDate.isAtSameMomentAs(selectedDateRange!.start) ||
                  classDate.isAtSameMomentAs(selectedDateRange!.end) ||
                  (classDate.isAfter(selectedDateRange!.start) &&
                      classDate.isBefore(selectedDateRange!.end))) {
                totalClasses++;
                if (value == 'p') {
                  presentCount++;
                }
              }
            } catch (e) {
              print("Error parsing date: $key - $e");
            }
          }
        });

        // ✅ Ensure attendance data is updated properly
        attendanceData[regNo]!['totalClasses'] = totalClasses;
        attendanceData[regNo]!['presentClasses'] = presentCount;
        attendanceData[regNo]!['percentage'] =
            totalClasses > 0 ? (presentCount / totalClasses) * 100 : 0.0;

        print(
            "✅ Processed: $name ($regNo) - Total: $totalClasses, Present: $presentCount, Percentage: ${attendanceData[regNo]!['percentage']}%");
      }
    }
  }

  int _compareLastThreeDigits(String a, String b) {
    if (a.length < 3 || b.length < 3) {
      print("⚠️ Invalid registration numbers: $a, $b");
      return 0;
    }

    String lastThreeDigitsA = a.substring(a.length - 3);
    String lastThreeDigitsB = b.substring(b.length - 3);

    return lastThreeDigitsA.compareTo(lastThreeDigitsB);
  }

  void _filterByPercentage(double threshold) {
    setState(() {
      percentageThreshold = threshold;
      selectedSetting = 'Percentage'; // Update selectedSetting
    });
    _fetchAttendanceDataWithinDateRange();
  }

  void _filterByDates(DateTimeRange dateRange) {
    setState(() {
      selectedDateRange = dateRange;
      selectedSetting = 'Dates'; // Update selectedSetting
    });
    _fetchAttendanceDataWithinDateRange(); // Fetch data within the selected date range
  }

  void _clearFilters() {
    setState(() {
      percentageThreshold = 0.0;
      selectedDateRange = null;
      selectedSetting = 'None'; // Reset selectedSetting
    });
    _fetchAttendanceData();
  }

  List<MapEntry<String, Map<String, dynamic>>> _filteredEntries() {
    if (selectedSetting == 'Percentage' && percentageThreshold > 0) {
      return attendanceData.entries.where((entry) {
        bool hasSubject = entry.value.keys.any((key) => key != 'name');
        if (!hasSubject) return false;
        String subject = entry.value.keys
            .firstWhere((key) => key != 'name', orElse: () => '');
        double percentage = entry.value['percentage'] ?? 0.0;
        return percentage <= percentageThreshold;
      }).toList();
    } else if (selectedSetting == 'Dates' && selectedDateRange != null) {
      return attendanceData.entries.toList();
    } else if (selectedSetting == 'None') {
      return attendanceData.entries.toList();
    } else {
      return attendanceData.entries.toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    List<MapEntry<String, Map<String, dynamic>>> filteredAttendanceData =
        _filteredEntries();

    return Scaffold(
      appBar: AppBar(
        title: Text('Attendance Report'),
        backgroundColor: const Color.fromARGB(255, 97, 167, 214),
        actions: [
          IconButton(
            icon: Icon(Icons.filter_list),
            onPressed: _showPercentageDialog,
          ),
          IconButton(
            icon: Icon(Icons.date_range),
            onPressed: _showDateRangeDialog,
          ),
          IconButton(
            icon: Icon(Icons.clear),
            onPressed: _clearFilters,
          ),
          IconButton(
            icon: Icon(Icons.download),
            onPressed: _generateAndSavePDF,
          ),
        ],
      ),
      body: isLoading
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Generating report...'),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: 300, // Set your desired width here
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: selectedClassedSubject,
                      items: classedSubjects.map((String value) {
                        return DropdownMenuItem<String>(
                          value: value,
                          child: Text(value),
                        );
                      }).toList(),
                      onChanged: (value) async {
                        setState(() {
                          selectedClassedSubject = value!;
                        });
                        await _fetchAttendanceData(); // Fetch new data when dropdown changes
                      },
                    ),
                  ),
                ),
                if (selectedSetting == 'Percentage' &&
                    percentageThreshold > 0 &&
                    selectedDateRange != null)
                  Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: Text(
                        'Less than $percentageThreshold percent\nAs on ${format.format(selectedDateRange!.start)} to ${format.format(selectedDateRange!.end)}'),
                  ),
                if (selectedSetting == 'Percentage' &&
                    percentageThreshold > 0 &&
                    selectedDateRange == null)
                  Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: Text('Less than $percentageThreshold percent'),
                  ),
                if (selectedSetting == 'Dates' && selectedDateRange != null)
                  Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: Text(
                        'As on ${format.format(selectedDateRange!.start)} to ${format.format(selectedDateRange!.end)}'),
                  ),
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Text(
                      'Number of students: ${filteredAttendanceData.length}'),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.vertical,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        columns: [
                          DataColumn(label: Text('Roll')),
                          DataColumn(label: Text('Name')),
                          DataColumn(label: Text('Present')),
                          DataColumn(label: Text('%')),
                        ],
                        rows: filteredAttendanceData.map((entry) {
                          String regNo = entry.key;
                          Map<String, dynamic> data = entry.value;
                          String name = data['name'];
                          String lastThreeDigits =
                              regNo.padLeft(3, '0').substring(regNo.length - 3);
                          String subject = data.keys.firstWhere(
                              (key) => key != 'name',
                              orElse: () => '');
                          double percentage = data['percentage'] ?? 0.0;
                          int present = data['presentClasses'] ?? 0;
                          int total = data['totalClasses'] ?? 0;

                          return DataRow(cells: [
                            DataCell(Text(lastThreeDigits)),
                            DataCell(Container(child: Text(name), width: 90.0)),
                            DataCell(Text('${present.toString()}($total)')),
                            DataCell(Container(
                                width: 40.0,
                                child: Text(percentage.toStringAsFixed(1)))),
                          ]);
                        }).toList(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
      backgroundColor: const Color.fromARGB(255, 151, 195, 220),
    );
  }

  Future<void> _showPercentageDialog() async {
    double? result = await showDialog<double>(
      context: context,
      builder: (BuildContext context) {
        double tempThreshold = percentageThreshold;

        return AlertDialog(
          title: Text('Filter by Percentage'),
          content: TextField(
            keyboardType: TextInputType.number,
            onChanged: (value) {
              tempThreshold = double.tryParse(value) ?? 0.0;
            },
            decoration: InputDecoration(hintText: "Enter percentage threshold"),
          ),
          actions: <Widget>[
            TextButton(
              child: Text('Cancel'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: Text('Apply'),
              onPressed: () {
                Navigator.of(context).pop(tempThreshold);
              },
            ),
          ],
        );
      },
    );

    if (result != null) {
      _filterByPercentage(result);
    }
  }

  Future<void> _showDateRangeDialog() async {
    DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      initialDateRange: selectedDateRange,
    );

    if (picked != null && picked != selectedDateRange) {
      _filterByDates(picked);
    }
  }

  Future<pw.Font> _loadFont(String path) async {
    final fontData = await rootBundle.load(path);
    return pw.Font.ttf(fontData);
  }

  // PDF Generation Function
  Future<void> _generateAndSavePDF() async {
    final pdf = pw.Document();

    // Load fonts
    final font = await _loadFont('assets/fonts/Roboto-Regular.ttf');
    final boldFont = await _loadFont('assets/fonts/Roboto-Bold.ttf');

    // Extract section and year
    List<String> parts = selectedClassedSubject.split(' ');
    String section = parts.removeLast();
    String selectedsubject = parts.join(' ');
    // Extract the required parts from section
    String firstPart = section.substring(0, 2); // First two characters
    String secondPart = section.substring(2, 4); // Next two characters

    // Extract the remaining part of the section
    String remainingPart = section.substring(4, section.length - 1); // "BECSE"
    String lastChar = section[section.length - 1]; // Last character

    // Format the section as: yyXX-yyYY <remainingPart> '<lastChar>'
    String formattedSection =
        '20$firstPart-20$secondPart $remainingPart \'$lastChar\'';

    // Attempt to extract year from parts, else use current year

    // Prepare data for PDF (use filtered entries)
    List<MapEntry<String, Map<String, dynamic>>> dataEntries =
        _filteredEntries();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) => [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('Sri Sivasubramaniya Nadar College of Engineering',
                  style: pw.TextStyle(
                      fontSize: 20, font: boldFont, color: PdfColors.blue)),
              pw.SizedBox(height: 8),
              pw.Text('Attendance Report',
                  style: pw.TextStyle(fontSize: 24, font: boldFont)),
              pw.SizedBox(height: 16),
              pw.Text('Subject: ${selectedsubject}',
                  style: pw.TextStyle(fontSize: 16, font: boldFont)),
              pw.SizedBox(height: 10),
              pw.Text('Faculty: ${widget.facultyName}',
                  style: pw.TextStyle(fontSize: 14, font: boldFont)),
              pw.SizedBox(height: 10),
              pw.Text('Generated on: $currentDate',
                  style: pw.TextStyle(font: font)),
              pw.SizedBox(height: 10),
              pw.Text('Section: $formattedSection',
                  style: pw.TextStyle(font: font)),
              if (percentageThreshold > 0)
                pw.Text(
                    'Threshold Percentage: ${percentageThreshold.toStringAsFixed(2)}%',
                    style: pw.TextStyle(font: font)),
              if (selectedDateRange != null)
                pw.Text(
                    'Date Range: ${format.format(selectedDateRange!.start)} - ${format.format(selectedDateRange!.end)}',
                    style: pw.TextStyle(font: font)),
              pw.SizedBox(height: 16),
            ],
          ),
          pw.Table.fromTextArray(
            headers: ['Reg No', 'Name', 'Percentage', 'Present'],
            headerStyle:
                pw.TextStyle(fontWeight: pw.FontWeight.bold, font: boldFont),
            headerDecoration: pw.BoxDecoration(color: PdfColors.grey300),
            cellStyle: pw.TextStyle(font: font),
            data: dataEntries.map((entry) {
              String regNo = entry.key;
              String name = entry.value['name'] as String? ?? '';
              // Extract last three digits

              // Get the subject percentage
              String subject = entry.value.keys
                  .firstWhere((key) => key != 'name', orElse: () => '');

              double percentage = entry.value['percentage'];
              int present = entry.value['presentClasses'];
              int total = entry.value['totalClasses'];
              String presenttotal =
                  present.toString() + '(' + total.toString() + ')';

              return [regNo, name, percentage.toStringAsFixed(1), presenttotal];
            }).toList(),
          ),
        ],
      ),
    );

    try {
      // **NEW: Request permissions (from 2nd code)**
      if (Platform.isAndroid) {
        var status = await Permission.storage.status;
        if (!status.isGranted) {
          await Permission.storage.request();
        }
      }

      // **NEW: Generate PDF bytes first (from 2nd code)**
      final pdfBytes = await pdf.save();

      // **NEW: Get directory path from user (from 2nd code)**
      String? selectedDirectory = await FilePicker.platform.getDirectoryPath();

      if (selectedDirectory == null) {
        // **NEW: Handle user cancellation (from 2nd code)**
        if (mounted && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Save cancelled')),
          );
        }
        return;
      }

      // **MODIFIED: Use selected directory instead of hardcoded Downloads**
      String baseFileName = '${section}_Report.pdf';
      String filePath =
          '$selectedDirectory/$baseFileName'; // Changed from directory.path to selectedDirectory
      int counter = 1;

      // If the file already exists, append a number to the filename
      while (await File(filePath).exists()) {
        filePath =
            '$selectedDirectory/${section}_Report($counter).pdf'; // Changed from directory.path to selectedDirectory
        counter++;
      }

      final file = File(filePath);
      await file.writeAsBytes(
          pdfBytes); // **MODIFIED: Use pdfBytes instead of pdf.save()**

      // **MODIFIED: Added mounted check (from 2nd code)**
      if (mounted && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('PDF saved to ${file.path}')),
        );
      }
    } catch (e) {
      print('Error saving PDF: $e');
      // **MODIFIED: Added mounted check (from 2nd code)**
      if (mounted && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save PDF')),
        );
      }
    }
  }
}
