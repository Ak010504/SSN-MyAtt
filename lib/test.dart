import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:attendance/faculty_log.dart';
import 'package:intl/intl.dart';

class SubjectDetailsWidget extends StatefulWidget {
  final String subject;
  final String section;
  final String time;
  final DateTime? selectedDate;

  const SubjectDetailsWidget({
    required this.subject,
    required this.section,
    required this.time,
    this.selectedDate,
    Key? key,
  }) : super(key: key);

  @override
  _SubjectDetailsWidgetState createState() => _SubjectDetailsWidgetState();
}

class _SubjectDetailsWidgetState extends State<SubjectDetailsWidget> {
  Map<String, bool> buttonStates = {};
  Map<String, String> attendanceData = {};
  Map<String, String> studentNames = {};
  List<String> sortedKeys = [];
  bool isLoading = true;
  bool hasShownError = false;

  bool isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadAttendanceData();
  }

  Future<void> _loadAttendanceData() async {
    final date = widget.selectedDate ?? DateTime.now();
    final formattedDate = '${date.day}-${date.month}-${date.year}';

    try {
      final classDoc =
          FirebaseFirestore.instance.collection('classes').doc(widget.section);
      final snapshot = await classDoc.get();

      if (snapshot.exists) {
        final data = snapshot.data();
        if (data != null) {
          final List<String> keys = [];
          final List<Future<void>> futures = [];

          data.forEach((key, value) {
            if (value is List<dynamic>) {
              String roll = value[0];
              String name = value[1];

              // Check if the roll number is a valid number (digits only)
              if (roll.trim().isNotEmpty && RegExp(r'^\d+$').hasMatch(roll)) {
                studentNames[roll] = name;
                keys.add(roll);

                futures.add(
                    _fetchStudentAttendance(classDoc, roll, formattedDate));
              } else {
                print('Invalid roll number: $roll'); // Log invalid roll numbers
              }
            }
          });

          await Future.wait(futures);

          // Sort the keys based on the last three digits
          keys.sort((a, b) {
            String lastThreeDigitsA = a.padLeft(3, '0').substring(a.length - 3);
            String lastThreeDigitsB = b.padLeft(3, '0').substring(b.length - 3);
            return lastThreeDigitsA.compareTo(lastThreeDigitsB);
          });

          setState(() {
            sortedKeys = keys;
            isLoading = false;
            hasShownError = false;
          });
        }
      }
    } catch (error) {
      print('Error fetching timetable data: $error');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error fetching timetable data'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _fetchStudentAttendance(
    DocumentReference classDoc,
    String roll,
    String formattedDate,
  ) async {
    try {
      final studentDoc = classDoc.collection(roll).doc(widget.subject);
      final snapshot = await studentDoc.get();

      if (snapshot.exists) {
        final data = snapshot.data();
        if (data != null) {
          for (var key in data.keys) {
            if (key.split(' -')[0] ==
                formattedDate + " " + widget.time.split('-')[0].split(' ')[0]) {
              attendanceData[roll] = data[key] == 'p' ? 'p' : 'a';
              buttonStates[roll] = data[key] != 'p';
              _showErrorOnce("Attendance already taken");
              return;
            }
          }
        }
      }

      // For non-lab subjects, default to present
      if (!isLabSubject()) {
        attendanceData[roll] = 'p';
        buttonStates[roll] = false;
      }
    } catch (error) {
      print('Error fetching student attendance: $error');
    }
  }

  bool isLabSubject() {
    return widget.subject.trim().toLowerCase().split(' ').last == "lab" ||
        widget.subject.trim().toLowerCase().split(' ').last == "laboratory";
  }

  int getTotalStudents() {
    return sortedKeys.length;
  }

  int getPresentCount() {
    return attendanceData.values.where((status) => status == 'p').length;
  }

  int getAbsentCount() {
    return attendanceData.values.where((status) => status == 'a').length;
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return Scaffold(
        appBar: AppBar(
          title: const Text(
            "ATTENDANCE",
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          centerTitle: true,
          backgroundColor: const Color.fromARGB(255, 97, 167, 214),
        ),
        backgroundColor: const Color.fromARGB(255, 151, 195, 220),
        body: const Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    int totalStudents = getTotalStudents();
    int presentCount = getPresentCount();
    int absentCount = getAbsentCount();

    bool isLab = isLabSubject();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "ATTENDANCE",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        backgroundColor: const Color.fromARGB(255, 97, 167, 214),
      ),
      backgroundColor: const Color.fromARGB(255, 151, 195, 220),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Text('Total: $totalStudents',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    Text('Present: $presentCount',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    Text('Absent: $absentCount',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  widget.selectedDate != null
                      ? DateFormat('dd-MM-yyyy').format(widget.selectedDate!)
                      : 'No date selected',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  widget.subject,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: sortedKeys.length,
              itemBuilder: (context, index) {
                final roll = sortedKeys[index];
                final studentName = studentNames[roll] ?? 'Unknown';

                final isAbsent = attendanceData[roll] == 'a';
                final isPresent = attendanceData[roll] == 'p';

                String lastThreeChars =
                    roll.length >= 3 ? roll.substring(roll.length - 3) : roll;

                return Padding(
                  padding: const EdgeInsets.symmetric(
                      vertical: 8.0, horizontal: 16.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          onPressed: isLab
                              ? null // Disable button for lab subjects
                              : () {
                                  setState(() {
                                    buttonStates[roll] = !buttonStates[roll]!;
                                    attendanceData[roll] =
                                        buttonStates[roll]! ? 'a' : 'p';
                                  });
                                },
                          style: ButtonStyle(
                            backgroundColor: MaterialStateProperty.all<Color>(
                                isAbsent ? Colors.red : Colors.white),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.start,
                            children: [
                              const SizedBox(width: 10.0),
                              Text(lastThreeChars),
                              const SizedBox(width: 70.0),
                              Text(studentName),
                            ],
                          ),
                        ),
                      ),
                      if (isLab) ...[
                        const SizedBox(width: 10),
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              if (isPresent) {
                                attendanceData.remove(roll); // Unmark
                              } else {
                                attendanceData[roll] = 'p'; // Mark present
                              }
                            });
                          },
                          child: Container(
                            width: 40,
                            height: 40,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isPresent ? Colors.green : Colors.white,
                              border: Border.all(color: Colors.black),
                            ),
                            child: const Text('P',
                                style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              if (isAbsent) {
                                attendanceData.remove(roll); // Unmark
                              } else {
                                attendanceData[roll] = 'a'; // Mark absent
                              }
                            });
                          },
                          child: Container(
                            width: 40,
                            height: 40,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isAbsent ? Colors.red : Colors.white,
                              border: Border.all(color: Colors.black),
                            ),
                            child: const Text('A',
                                style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: isSubmitting
                ? const CircularProgressIndicator() // 🔥 Loader while submitting
                : ElevatedButton(
                    onPressed: () async {
                      setState(() {
                        isSubmitting = true; // 🔥 Start loader
                      });

                      await submitAttendance();

                      setState(() {
                        isSubmitting = false; // 🔥 Stop loader
                      });

                      Navigator.pushAndRemoveUntil(
                        context,
                        MaterialPageRoute(
                            builder: (context) => const FacultyLog()),
                        (Route<dynamic> route) => false,
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                    ),
                    child: const Text('Submit'),
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> submitAttendance() async {
    final date = widget.selectedDate ?? DateTime.now();
    final formattedDate = '${date.day}-${date.month}-${date.year}';

    String sectionName = widget.section;
    String? baseSection;
    if (sectionName.contains('_')) {
      baseSection = sectionName.split('_')[0];
    }

    String sectionPrefix = widget.section.substring(0, 4);
    final semRef =
        FirebaseFirestore.instance.collection('sem_ref').doc(sectionPrefix);
    final semSnapshot = await semRef.get();

    String? semesterValue;
    if (semSnapshot.exists) {
      semesterValue = semSnapshot.data()?['Sem'];
    }

    if (semesterValue == null) {
      print('Semester value not found for section prefix: $sectionPrefix');
      return;
    }

    final snapshot = await FirebaseFirestore.instance
        .collection('classes')
        .doc(widget.section)
        .get();
    final data = snapshot.data();

    Set<String> originalStudentRegNos = {};
    if (data != null) {
      for (var key in data.keys) {
        if (data[key] is List<dynamic>) {
          List<dynamic> list = data[key];
          String roll = list[0];
          originalStudentRegNos.add(roll);
        }
      }
    }

    final times = widget.time.split('-');
    final startTime = times[0];
    final endTime = times[1];

    final startHourMinute = startTime.split(':').map(int.parse).toList();
    final endHourMinute = endTime.split(':').map(int.parse).toList();

    final startMinutes = startHourMinute[0] * 60 + startHourMinute[1];
    final endMinutes = endHourMinute[0] * 60 + endHourMinute[1];

    final timeDifference = endMinutes - startMinutes;
    final numPeriods = (timeDifference / 45).floor();

    // --- Pass 1: Write attendance status + Sem using batch ---
    final batch = FirebaseFirestore.instance.batch();

    void addToBatch(
        String studentId, String status, String periodTime, String section) {
      final attendanceRef = FirebaseFirestore.instance
          .collection('classes')
          .doc(section)
          .collection(studentId)
          .doc(widget.subject);

      batch.set(
          attendanceRef,
          {
            'Sem': semesterValue,
            periodTime: status,
          },
          SetOptions(merge: true));
    }

    if (numPeriods == 1) {
      for (var entry in attendanceData.entries) {
        String studentId = entry.key;
        String? status = entry.value;

        if (status != null || !isLabSubject()) {
          String periodTime = '$formattedDate $startTime -${startMinutes + 45}';
          addToBatch(studentId, status ?? 'p', periodTime, widget.section);

          if (baseSection != null &&
              originalStudentRegNos.contains(studentId)) {
            addToBatch(studentId, status ?? 'p', periodTime, baseSection);
          }
        }
      }
    } else {
      for (int period = 0; period < numPeriods; period++) {
        for (var entry in attendanceData.entries) {
          String studentId = entry.key;
          String? status = entry.value;

          if (status != null || !isLabSubject()) {
            String periodTime =
                '$formattedDate $startTime-${startMinutes + 45 * (period + 1)}';
            addToBatch(studentId, status ?? 'p', periodTime, widget.section);

            if (baseSection != null &&
                originalStudentRegNos.contains(studentId)) {
              addToBatch(studentId, status ?? 'p', periodTime, baseSection);
            }
          }
        }
      }
    }

    // Commit batch writes first
    await batch.commit();

    // --- Pass 2: Recalculate percentage & totalClasses for each student ---
    Future<void> recalcAttendance(String studentId, String section) async {
      final attendanceRef = FirebaseFirestore.instance
          .collection('classes')
          .doc(section)
          .collection(studentId)
          .doc(widget.subject);

      final snapshot = await attendanceRef.get();
      final attendanceData = snapshot.data() as Map<String, dynamic>?;

      if (attendanceData == null || attendanceData.isEmpty) {
        return;
      }

      final dataToCount = Map.of(attendanceData);
      dataToCount.remove('percentage');
      dataToCount.remove('totalClasses');
      dataToCount.remove('Sem');

      final totalEntries = dataToCount.length;
      final absentCount =
          dataToCount.values.where((value) => value == 'a').length;
      final presentCount = totalEntries - absentCount;
      final attendancePercentage =
          totalEntries > 0 ? (presentCount / totalEntries) * 100 : 0.0;

      await attendanceRef.set({
        'percentage': attendancePercentage,
        'totalClasses': totalEntries,
      }, SetOptions(merge: true));
    }

    for (var entry in attendanceData.entries) {
      String studentId = entry.key;

      await recalcAttendance(studentId, widget.section);

      if (baseSection != null && originalStudentRegNos.contains(studentId)) {
        await recalcAttendance(studentId, baseSection);
      }
    }
  }

  void _showErrorOnce(String message) {
    if (!hasShownError) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.red,
        ),
      );
      hasShownError = true;
    }
  }
}
