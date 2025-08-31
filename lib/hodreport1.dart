import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:flutter/services.dart' show rootBundle;
import 'dart:io';

import 'package:permission_handler/permission_handler.dart';

class HodReport extends StatefulWidget {
  final String facultyName;
  final List<String> subjects; // Accept list of subjects

  HodReport({required this.facultyName, required this.subjects});

  @override
  _HodReportState createState() => _HodReportState();
}

class _HodReportState extends State<HodReport> {
  List<String> years = [];
  String selectedYear = '';
  String selectedSection = 'A';
  String selectedSubject = 'All';
  List<String> subjects = [];
  Map<String, Map<String, dynamic>> attendanceData = {};
  DateFormat format = DateFormat('dd-MM-yyyy');
  bool isLoading = true;
  bool hasData = true; // Track whether there is data to show
  double? thresholdPercentage;
  DateTimeRange? selectedDateRange;
  String currentDate = DateFormat('dd-MM-yyyy').format(DateTime.now());

  @override
  void initState() {
    super.initState();
    _fetchYears();
  }

  Future<void> _fetchYears() async {
    try {
      String userId = FirebaseAuth.instance.currentUser!.uid;
      DocumentSnapshot<Map<String, dynamic>> userSnapshot =
          await FirebaseFirestore.instance
              .collection('users')
              .doc(userId)
              .get();

      if (userSnapshot.exists) {
        List<dynamic> yearsList = userSnapshot.get('years');
        setState(() {
          years = yearsList.cast<String>();
          selectedYear = years.isNotEmpty ? years[0] : '';
          _fetchSubjects();
        });
      } else {
        print('User document for $userId does not exist or is not HOD.');
      }
    } catch (error) {
      print('Error fetching years: $error');
    }
  }

  Future<void> _fetchSubjects() async {
    if (selectedYear.isEmpty) return;

    try {
      String combinedId = '$selectedYear$selectedSection';
      DocumentSnapshot<Map<String, dynamic>> classSnapshot =
          await FirebaseFirestore.instance
              .collection('classes')
              .doc(combinedId)
              .get();

      if (classSnapshot.exists) {
        final data = classSnapshot.data();
        if (data != null) {
          Set<String> fetchedSubjects = {};

          // ✅ Fetch semester reference from 'sem_ref'
          final DocumentSnapshot<Map<String, dynamic>> semReferSnapshot =
              await FirebaseFirestore.instance
                  .collection('sem_ref')
                  .doc(selectedYear.substring(0, 4))
                  .get();

          final Map<String, dynamic> semData = semReferSnapshot.data() ?? {};
          final String semAdmin = semData['Sem']?.toString() ?? '';

          print("✅ Admin Semester Reference: $semAdmin");

          await Future.wait(data.keys.map((key) async {
            String regno = data[key][0];

            QuerySnapshot<Map<String, dynamic>> subCollectionSnapshot =
                await FirebaseFirestore.instance
                    .collection('classes')
                    .doc(combinedId)
                    .collection(regno)
                    .get();

            for (var doc in subCollectionSnapshot.docs) {
              if (doc.id == 'info') continue; // Skip 'info' document

              final subjectData = doc.data();
              final String subjectSem = subjectData['Sem']?.toString() ??
                  ''; // Get subject's Sem field

              print("🔍 Checking Subject: ${doc.id}, Sem: $subjectSem");

              // ✅ Add subject only if 'Sem' exists and matches semAdmin
              if (subjectSem.isNotEmpty && subjectSem == semAdmin) {
                fetchedSubjects.add(doc.id);
                print("✅ Added: ${doc.id}");
              } else {
                print("❌ Skipped: ${doc.id} (Sem mismatch)");
              }
            }
          }));

          setState(() {
            subjects = ['All'] + fetchedSubjects.toList();
            selectedSubject = subjects[0]; // Reset selected subject to 'All'
            _fetchAttendanceData(); // Fetch attendance data for the new section
          });
        }
      } else {
        setState(() {
          attendanceData.clear();
          hasData = false;
          isLoading = false;
        });
      }
    } catch (error) {
      print('❌ Error fetching subjects: $error');
      setState(() {
        isLoading = false;
      });
    }
  }

  void _onSectionChanged(String? newValue) {
    setState(() {
      selectedSection = newValue!;
      _fetchSubjects(); // Fetch subjects for the new section
    });
  }

  Future<void> _fetchAttendanceData() async {
    setState(() {
      isLoading = true;
      hasData = true;
    });

    if (selectedYear.isEmpty || selectedSection.isEmpty) {
      setState(() {
        isLoading = false;
      });
      return;
    }

    try {
      String combinedId = '$selectedYear$selectedSection';
      DocumentSnapshot<Map<String, dynamic>> classSnapshot =
          await FirebaseFirestore.instance
              .collection('classes')
              .doc(combinedId)
              .get();

      if (classSnapshot.exists) {
        final data = classSnapshot.data();
        if (data != null) {
          attendanceData.clear();
          await Future.wait(data.keys.map((key) async {
            String regno = data[key][0];
            String name = data[key][1];
            int totalClasses = 0;
            int presentCount = 0;

            if (selectedSubject == 'All') {
              await Future.wait(subjects
                  .where((subject) => subject != 'All')
                  .map((subject) async {
                DocumentSnapshot<Map<String, dynamic>> subjectSnapshot =
                    await FirebaseFirestore.instance
                        .collection('classes')
                        .doc(combinedId)
                        .collection(regno)
                        .doc(subject)
                        .get();
                if (subjectSnapshot.exists) {
                  final subjectData = subjectSnapshot.data();
                  if (subjectData != null) {
                    subjectData.forEach((key, value) {
                      if (key != 'percentage' &&
                          key != 'totalClasses' &&
                          key != 'Sem') {
                        totalClasses++;
                        if (value == 'p') {
                          presentCount++;
                        }
                      }
                    });
                  }
                }
              }));

              // Only add the student if they have at least one class
              if (totalClasses >= 1) {
                double percentage = totalClasses > 0
                    ? (presentCount / totalClasses) * 100
                    : 0.0;

                attendanceData[regno] = {
                  'name': name,
                  'totalClasses': totalClasses,
                  'presentCount': presentCount,
                  'percentage': percentage,
                };
              }
            } else {
              DocumentSnapshot<Map<String, dynamic>> selectedSubjectSnapshot =
                  await FirebaseFirestore.instance
                      .collection('classes')
                      .doc(combinedId)
                      .collection(regno)
                      .doc(selectedSubject)
                      .get();
              if (selectedSubjectSnapshot.exists) {
                final selectedSubjectData = selectedSubjectSnapshot.data();
                if (selectedSubjectData != null) {
                  selectedSubjectData.forEach((key, value) {
                    if (key != 'percentage' &&
                        key != 'totalClasses' &&
                        key != 'Sem') {
                      totalClasses++;
                      if (value == 'p') {
                        presentCount++;
                      }
                    }
                  });
                }
              }

              // Only add the student if they have at least one class
              if (totalClasses >= 1) {
                double percentage = totalClasses > 0
                    ? (presentCount / totalClasses) * 100
                    : 0.0;

                attendanceData[regno] = {
                  'name': name,
                  'totalClasses': totalClasses,
                  'presentCount': presentCount,
                  'percentage': percentage,
                };
              }
            }
          }));

          // Sort the data by registration number
          final sortedEntries = attendanceData.entries.toList()
            ..sort((a, b) => a.key.compareTo(b.key));

          setState(() {
            attendanceData = Map.fromEntries(sortedEntries);
            isLoading = false;
            hasData = attendanceData.isNotEmpty;
          });
        } else {
          setState(() {
            attendanceData.clear(); // Clear previous data
            hasData = false;
            isLoading = false;
          });
        }
      } else {
        setState(() {
          attendanceData.clear(); // Clear previous data
          hasData = false;
          isLoading = false;
        });
      }
    } catch (error) {
      print('Error fetching attendance data: $error');
      setState(() {
        attendanceData.clear(); // Clear previous data
        isLoading = false;
      });
    }
  }

  Future<void> _fetchAttendanceDataWithinDateRange() async {
    setState(() {
      isLoading = true;
      hasData = true;
    });

    if (selectedYear.isEmpty ||
        selectedSection.isEmpty ||
        selectedDateRange == null) {
      setState(() {
        isLoading = false;
      });
      return;
    }

    try {
      String combinedId = '$selectedYear$selectedSection';
      DocumentSnapshot<Map<String, dynamic>> classSnapshot =
          await FirebaseFirestore.instance
              .collection('classes')
              .doc(combinedId)
              .get();

      if (classSnapshot.exists) {
        final data = classSnapshot.data();
        if (data != null) {
          attendanceData.clear();
          await Future.wait(data.keys.map((key) async {
            String regno = data[key][0];
            String name = data[key][1];
            int totalClasses = 0;
            int presentCount = 0;

            if (selectedSubject == 'All') {
              await Future.wait(subjects
                  .where((subject) => subject != 'All')
                  .map((subject) async {
                DocumentSnapshot<Map<String, dynamic>> subjectSnapshot =
                    await FirebaseFirestore.instance
                        .collection('classes')
                        .doc(combinedId)
                        .collection(regno)
                        .doc(subject)
                        .get();
                if (subjectSnapshot.exists) {
                  final subjectData = subjectSnapshot.data();
                  if (subjectData != null) {
                    subjectData.forEach((key, value) {
                      if (key != 'percentage' &&
                          key != 'totalClasses' &&
                          key != 'Sem') {
                        DateTime classDate = format.parse(key.split(' ')[0]);
                        if ((classDate.isAfter(selectedDateRange!.start) ||
                                classDate.isAtSameMomentAs(
                                    selectedDateRange!.start)) &&
                            (classDate.isBefore(selectedDateRange!.end) ||
                                classDate.isAtSameMomentAs(
                                    selectedDateRange!.end))) {
                          totalClasses++;
                          if (value == 'p') {
                            presentCount++;
                          }
                        }
                      }
                    });
                  }
                }
              }));

              // Only add the student if they have at least one class
              if (totalClasses >= 1) {
                double percentage = totalClasses > 0
                    ? (presentCount / totalClasses) * 100
                    : 0.0;

                attendanceData[regno] = {
                  'name': name,
                  'totalClasses': totalClasses,
                  'presentCount': presentCount,
                  'percentage': percentage,
                };
              }
            } else {
              DocumentSnapshot<Map<String, dynamic>> selectedSubjectSnapshot =
                  await FirebaseFirestore.instance
                      .collection('classes')
                      .doc(combinedId)
                      .collection(regno)
                      .doc(selectedSubject)
                      .get();
              if (selectedSubjectSnapshot.exists) {
                final selectedSubjectData = selectedSubjectSnapshot.data();
                if (selectedSubjectData != null) {
                  selectedSubjectData.forEach((key, value) {
                    if (key != 'percentage' &&
                        key != 'totalClasses' &&
                        key != 'Sem') {
                      DateTime classDate = format.parse(key.split(' ')[0]);
                      if ((classDate.isAfter(selectedDateRange!.start) ||
                              classDate.isAtSameMomentAs(
                                  selectedDateRange!.start)) &&
                          (classDate.isBefore(selectedDateRange!.end) ||
                              classDate
                                  .isAtSameMomentAs(selectedDateRange!.end))) {
                        totalClasses++;
                        if (value == 'p') {
                          presentCount++;
                        }
                      }
                    }
                  });
                }
              }

              // Only add the student if they have at least one class
              if (totalClasses >= 1) {
                double percentage = totalClasses > 0
                    ? (presentCount / totalClasses) * 100
                    : 0.0;

                attendanceData[regno] = {
                  'name': name,
                  'totalClasses': totalClasses,
                  'presentCount': presentCount,
                  'percentage': percentage,
                };
              }
            }
          }));

          // Sort the data by registration number
          final sortedEntries = attendanceData.entries.toList()
            ..sort((a, b) => a.key.compareTo(b.key));

          setState(() {
            attendanceData = Map.fromEntries(sortedEntries);
            isLoading = false;
            hasData = attendanceData.isNotEmpty;
          });
        } else {
          setState(() {
            attendanceData.clear(); // Clear previous data
            hasData = false;
            isLoading = false;
          });
        }
      } else {
        setState(() {
          attendanceData.clear(); // Clear previous data
          hasData = false;
          isLoading = false;
        });
      }
    } catch (error) {
      print('Error fetching attendance data within date range: $error');
      setState(() {
        attendanceData.clear(); // Clear previous data
        isLoading = false;
      });
    }
  }

  void _showThresholdDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        TextEditingController thresholdController =
            TextEditingController(text: thresholdPercentage?.toString() ?? '');
        return AlertDialog(
          title: Text('Set Threshold Percentage'),
          content: TextField(
            controller: thresholdController,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: 'Threshold Percentage'),
          ),
          actions: [
            TextButton(
              onPressed: () {
                setState(() {
                  thresholdPercentage =
                      double.tryParse(thresholdController.text);
                });
                Navigator.of(context).pop();
                _fetchAttendanceData(); // Fetch data again with new threshold
              },
              child: Text('OK'),
            ),
          ],
        );
      },
    );
  }

  void _selectDateRange() async {
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2022),
      lastDate: DateTime.now(),
    );
    if (picked != null && picked != selectedDateRange) {
      setState(() {
        selectedDateRange = picked;
        _fetchAttendanceDataWithinDateRange();
      });
    }
  }

  void _clearFilters() {
    setState(() {
      selectedSubject = 'All';
      selectedDateRange = null;
      thresholdPercentage = null;
      _fetchAttendanceData(); // Fetch data again with cleared filters
    });
  }

  @override
  Widget build(BuildContext context) {
    // Filter attendance data based on threshold
    List<MapEntry<String, Map<String, dynamic>>> filteredAttendanceData =
        attendanceData.entries.where((entry) {
      double percentage = entry.value['percentage'] ?? 0.0;
      return thresholdPercentage == null ||
          percentage <= (thresholdPercentage ?? 0);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text('Report'),
        backgroundColor: const Color.fromARGB(255, 97, 167, 214),
        actions: [
          IconButton(
            icon: Icon(Icons.filter_alt),
            onPressed: _showThresholdDialog,
          ),
          IconButton(
            icon: Icon(Icons.calendar_today),
            onPressed: _selectDateRange,
          ),
          IconButton(
            icon: Icon(Icons.clear),
            onPressed: _clearFilters,
          ),
          IconButton(
            icon: Icon(Icons.download),
            onPressed: () {
              _generateAndSavePDF(filteredAttendanceData);
            },
          ),
        ],
      ),
      body: isLoading
          ? Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(8.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButton<String>(
                          value: selectedYear,
                          items: years.map((String year) {
                            return DropdownMenuItem<String>(
                              value: year,
                              child: Text(year),
                            );
                          }).toList(),
                          onChanged: (String? newValue) {
                            setState(() {
                              selectedYear = newValue!;
                              _fetchSubjects();
                            });
                          },
                          isExpanded: true,
                        ),
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: DropdownButton<String>(
                          value: selectedSection,
                          items: ['A', 'B', 'C'].map((String section) {
                            return DropdownMenuItem<String>(
                              value: section,
                              child: Text(section),
                            );
                          }).toList(),
                          onChanged: _onSectionChanged,
                          isExpanded: true,
                        ),
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: DropdownButton<String>(
                          value: selectedSubject,
                          items: subjects.map((String subject) {
                            return DropdownMenuItem<String>(
                              value: subject,
                              child: Text(subject),
                            );
                          }).toList(),
                          onChanged: (String? newValue) {
                            setState(() {
                              selectedSubject = newValue!;
                              _fetchAttendanceData();
                            });
                          },
                          isExpanded: true,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 16),
                  if (thresholdPercentage != null)
                    Text(
                        'Threshold Percentage: ${thresholdPercentage!.toStringAsFixed(2)}'),
                  if (selectedDateRange != null)
                    Text(
                        'Date Range: ${format.format(selectedDateRange!.start)} - ${format.format(selectedDateRange!.end)}'),
                  SizedBox(height: 16),
                  if (!hasData)
                    Text('No classes exist for the selected year and section.'),
                  if (hasData)
                    Text('Showing ${filteredAttendanceData.length} students'),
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
                            DataColumn(
                                label: Text('  %'),
                                tooltip: 'Attendance Percentage'),
                          ],
                          rows: filteredAttendanceData.map((entry) {
                            String rollNumber = entry.key;
                            String lastThreeDigits = rollNumber.length >= 3
                                ? rollNumber.substring(rollNumber.length - 3)
                                : rollNumber;
                            return DataRow(
                              cells: [
                                DataCell(
                                    Container(child: Text(lastThreeDigits))),
                                DataCell(Container(
                                  child: Text(entry.value['name'] ?? ''),
                                  width: 90.0,
                                )),
                                DataCell(Text(
                                    '${(entry.value['presentCount'] ?? 0).toString()} (${entry.value['totalClasses']})')),
                                DataCell(Container(
                                  child: Text((entry.value['percentage'] ?? 0.0)
                                      .toStringAsFixed(1)),
                                  width: 40.0,
                                )),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
      backgroundColor: const Color.fromARGB(255, 151, 195, 220),
    );
  }

  int _calculateTotalClasses() {
    int totalClasses = 0;

    if (selectedYear.isEmpty || selectedSection.isEmpty) return totalClasses;

    try {
      String combinedId = '$selectedYear$selectedSection';
      DocumentSnapshot<Map<String, dynamic>> classSnapshot =
          FirebaseFirestore.instance.collection('classes').doc(combinedId).get()
              as DocumentSnapshot<Map<String, dynamic>>;

      if (classSnapshot.exists) {
        final data = classSnapshot.data();
        if (data != null) {
          totalClasses = data.values
              .map((info) => info[
                  2]) // Assuming the third element represents the total number of classes for each student
              .reduce((a, b) => a + b);
        }
      }
    } catch (error) {
      print('Error calculating total classes: $error');
    }

    return totalClasses;
  }

  Future<pw.Font> _loadFont(String path) async {
    final fontData = await rootBundle.load(path);
    return pw.Font.ttf(fontData);
  }

  Future<void> _generateAndSavePDF(
    List<MapEntry<String, Map<String, dynamic>>> filteredAttendanceData,
  ) async {
    final pdf = pw.Document();

    // Load fonts
    final font = await _loadFont('assets/fonts/Roboto-Regular.ttf');
    final boldFont = await _loadFont('assets/fonts/Roboto-Bold.ttf');

    // Append selectedYear and selectedSection to selectedSubject
    String formattedSelectedSubject =
        '${selectedSubject.trim()} $selectedYear$selectedSection';

    // Check if the formatted subject exists in widget.subjects
    bool includeFacultyName = widget.subjects
        .map((s) => s.toLowerCase().trim())
        .contains(formattedSelectedSubject.toLowerCase().trim());

    // Debugging prints
    print("Formatted Selected Subject: '$formattedSelectedSubject'");
    print("Subjects: ${widget.subjects.map((s) => s.trim()).toList()}");
    print("Include Faculty Name: $includeFacultyName");

    // Format section string
    String firstPart = selectedYear.substring(0, 2);
    String secondPart = selectedYear.substring(2, 4);
    String remainingPart = selectedYear.substring(4, selectedYear.length);

    String formattedSection =
        '20$firstPart-20$secondPart $remainingPart \'$selectedSection\'';

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) => [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'Sri Sivasubramaniya Nadar College of Engineering',
                style: pw.TextStyle(
                  fontSize: 20,
                  font: boldFont,
                  color: PdfColors.blue,
                ),
              ),
              pw.Text(
                'Attendance Report',
                style: pw.TextStyle(fontSize: 24, font: boldFont),
              ),
              pw.SizedBox(height: 16),
              pw.Text(
                selectedSubject != null && selectedSubject != 'All'
                    ? 'Subject: $selectedSubject'
                    : 'All Subject Report',
                style: pw.TextStyle(fontSize: 16, font: boldFont),
              ),
              pw.SizedBox(height: 10),
              if (includeFacultyName)
                pw.Text(
                  'Faculty: ${widget.facultyName}',
                  style: pw.TextStyle(fontSize: 14, font: boldFont),
                ),
              pw.SizedBox(height: 10),
              pw.Text(
                'Generated on: ${DateFormat('dd-MM-yyyy').format(DateTime.now())}',
                style: pw.TextStyle(font: font),
              ),
              pw.SizedBox(height: 10),
              pw.Text('Section: $formattedSection',
                  style: pw.TextStyle(font: font)),
              if (thresholdPercentage != null)
                pw.Text(
                  'Threshold Percentage: ${thresholdPercentage!.toStringAsFixed(2)}%',
                  style: pw.TextStyle(font: font),
                ),
              if (selectedDateRange != null)
                pw.Text(
                  'Date Range: ${format.format(selectedDateRange!.start)} - ${format.format(selectedDateRange!.end)}',
                  style: pw.TextStyle(font: font),
                ),
              pw.SizedBox(height: 16),
            ],
          ),
          pw.Table.fromTextArray(
            headers: ['Roll', 'Name', 'Percentage', 'Present (Total)'],
            headerStyle:
                pw.TextStyle(fontWeight: pw.FontWeight.bold, font: boldFont),
            headerDecoration: pw.BoxDecoration(color: PdfColors.grey300),
            cellStyle: pw.TextStyle(font: font),
            data: filteredAttendanceData.map((entry) {
              final name = entry.value['name'] as String? ?? '';
              final percentage = entry.value['percentage'] as double? ?? 0.0;
              final present = entry.value.containsKey('presentCount')
                  ? entry.value['presentCount'] as int
                  : 0;
              final total = entry.value.containsKey('totalClasses')
                  ? entry.value['totalClasses'] as int
                  : 0;
              final totalPresent = '$present ($total)';

              return [
                entry.key,
                name,
                '${percentage.toStringAsFixed(1)}%',
                totalPresent,
              ];
            }).toList(),
          ),
        ],
      ),
    );

    try {
      // Request permissions
      if (Platform.isAndroid) {
        var status = await Permission.storage.status;
        if (!status.isGranted) {
          await Permission.storage.request();
        }
      }

      // Generate PDF bytes
      final pdfBytes = await pdf.save();

      // Get directory path instead of using saveFile
      String? selectedDirectory = await FilePicker.platform.getDirectoryPath();

      if (selectedDirectory == null) {
        if (mounted && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Save cancelled')),
          );
        }
        return;
      }

      // Create file manually
      String baseFileName = '${selectedYear}${selectedSection}_Report.pdf';
      String filePath = '$selectedDirectory/$baseFileName';

      // Handle duplicate filenames
      int counter = 1;
      while (await File(filePath).exists()) {
        filePath =
            '$selectedDirectory/${selectedYear}${selectedSection}_Report($counter).pdf';
        counter++;
      }

      final file = File(filePath);
      await file.writeAsBytes(pdfBytes);

      if (mounted && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('PDF saved to $filePath')),
        );
      }
    } catch (e) {
      print('Error saving PDF: $e');
      if (mounted && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to save PDF')),
        );
      }
    }
  }
}
