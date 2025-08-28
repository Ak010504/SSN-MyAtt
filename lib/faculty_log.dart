import 'package:attendance/faculty_profile.dart';
import 'package:attendance/hodreport1.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:attendance/timetable.dart';
import 'package:attendance/auth/auth_service.dart';
import 'package:attendance/auth/login_screen.dart';
import 'package:attendance/report.dart';
import 'package:attendance/test.dart';
import 'package:attendance/timetable_display.dart';

class FacultyLog extends StatefulWidget {
  const FacultyLog({Key? key}) : super(key: key);

  @override
  State<FacultyLog> createState() => _FacultyLogState();
}

class _FacultyLogState extends State<FacultyLog> {
  late Map<String, dynamic> _timetableData = {}; // To store timetable data
  late List<MapEntry<String, List<dynamic>>> _sortedTimetable =
      []; // Sorted view
  late DateTime _selectedDate = DateTime.now(); // To store selected date
  String? _userNameInitials;
  List<String> _subjects = [];

  @override
  void initState() {
    super.initState();
    _fetchTimetableData(_selectedDate);
    _loadUserNameInitials();
    _fetchAndSetSubjects(); // Fetch allowed subjects based on sem_ref validation
  }

  void _fetchAndSetSubjects() async {
    try {
      final String userId = FirebaseAuth.instance.currentUser!.uid;
      final DocumentSnapshot<Map<String, dynamic>> userSnapshot =
          await FirebaseFirestore.instance
              .collection('users')
              .doc(userId)
              .get();

      final Map<String, dynamic> userData = userSnapshot.data() ?? {};
      print("User data from Firestore: $userData");

      final List<String> subjects =
          List<String>.from(userData['subjects'] ?? []);
      print("User subjects from Firestore: $subjects");

      final Set<String> processedSubjectsSet = {};

      for (var subject in subjects) {
        print("Processing subject: $subject");

        final List<String> parts = subject.split(' ');
        if (parts.isEmpty) {
          print("Skipping invalid subject format: $subject");
          continue;
        }

        // Extract last word
        String lastWord = parts.last;
        if (lastWord.length < 5) {
          print("Skipping due to insufficient length in last word: $lastWord");
          continue;
        }

        // Extract first 4 characters as fourDigitCode
        String fourDigitCode = lastWord.substring(0, 4);

        // Extract last character as semester digit
        String lastDigit = lastWord[lastWord.length - 1];

        // Remove last word from parts for final subject name
        parts.removeLast();

        print(
            "Extracted four-digit code: $fourDigitCode, Semester: $lastDigit");

        // Check if this four-digit code exists in 'sem_ref' collection
        final DocumentSnapshot<Map<String, dynamic>> semRefSnapshot =
            await FirebaseFirestore.instance
                .collection('sem_ref')
                .doc(fourDigitCode)
                .get();

        if (semRefSnapshot.exists) {
          print(
              "Found sem_ref document for code: $fourDigitCode, Data: ${semRefSnapshot.data()}");
          String semesterInDB = semRefSnapshot.get('Sem').toString();
          print("Semester in DB: $semesterInDB, Expected semester: $lastDigit");

          if (semesterInDB == lastDigit) {
            processedSubjectsSet
                .add(parts.join(' ')); // Add subject without last word
            print("Added subject to processed set: ${parts.join(' ')}");
          } else {
            print("Skipping subject due to semester mismatch.");
          }
        } else {
          print("No sem_ref document found for $fourDigitCode");
        }
      }

      setState(() {
        _subjects = processedSubjectsSet.toList();
        print("Allowed Subjects: $_subjects");
      });
    } catch (error) {
      print('Error fetching subjects: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "FACULTY",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Color.fromARGB(255, 106, 141, 227),
        centerTitle: true,
        actions: <Widget>[
          if (_userNameInitials != null)
            GestureDetector(
              onTap: () {
                _openPopupMenu(context);
              },
              child: Container(
                margin: EdgeInsets.only(
                    right: 16, left: 1), // Adjust left margin here
                padding: EdgeInsets.all(5),
                child: CircleAvatar(
                  child: Text(
                    _userNameInitials!.substring(0, 3),
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            )
        ],
      ),
      body: Stack(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFF8CC0FF), // Top color of the gradient
                  Color(0xFF3A48D5), // Bottom color of the gradient
                ],
              ),
            ),
            child: const SizedBox.expand(),
          ),
          SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.all(50.0),
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          _formatDate(_selectedDate),
                          style: const TextStyle(
                            fontSize: 20.0,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 30),
                      ],
                    ),
                  ),
                ),
                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _sortedTimetable.length,
                  itemBuilder: (BuildContext context, int index) {
                    // Get the sorted entry at the current index
                    final entry = _sortedTimetable[index];
                    final String key = entry.key;
                    final List<dynamic> data = entry.value;

                    // ✅ Modify section by removing the last character
                    String section = data[3].isNotEmpty
                        ? data[3].substring(0, data[3].length - 1)
                        : data[3];

                    // Check if subject is in _subjects (Filtered subjects)
                    if (!_subjects.contains(data[0])) {
                      return SizedBox
                          .shrink(); // Skip this subject if not allowed
                    }

                    // Create button with data
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                          vertical: 15.0, horizontal: 16.0),
                      child: SizedBox(
                        width: double.infinity,
                        child: Stack(
                          children: [
                            ElevatedButton(
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => SubjectDetailsWidget(
                                      subject: data[0],
                                      section:
                                          section, // ✅ Use modified section
                                      time: data[1],
                                      selectedDate: _selectedDate,
                                    ),
                                  ),
                                );
                              },
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.all(40.0),
                                backgroundColor: Colors.white,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      SizedBox(width: 40),
                                      Expanded(
                                        child: Text(
                                          'Subject: ${data[0]}',
                                          style: TextStyle(
                                            color:
                                                Color.fromARGB(255, 28, 61, 88),
                                            fontSize: 16.0,
                                          ),
                                          softWrap: true,
                                          overflow: TextOverflow.visible,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  if (data[2] != null && data[2].isNotEmpty)
                                    Row(
                                      children: [
                                        SizedBox(width: 40),
                                        Text(
                                          'Room No: ${data[2]}',
                                          style: TextStyle(
                                            color:
                                                Color.fromARGB(255, 28, 61, 88),
                                            fontSize: 16.0,
                                          ),
                                        ),
                                      ],
                                    ),
                                  const SizedBox(height: 5),
                                  Row(
                                    children: [
                                      SizedBox(width: 40),
                                      Text(
                                        'Time: ${data[1]}',
                                        style: TextStyle(
                                          color:
                                              Color.fromARGB(255, 28, 61, 88),
                                          fontSize: 16.0,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  Row(
                                    children: [
                                      SizedBox(width: 40),
                                      Text(
                                        'Section: $section', // ✅ Display modified section
                                        style: TextStyle(
                                          color:
                                              Color.fromARGB(255, 28, 61, 88),
                                          fontSize: 16.0,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  if (data[4] == 'yes')
                                    Row(
                                      children: [
                                        SizedBox(width: 40),
                                        Text(
                                          'Substitution',
                                          style: TextStyle(
                                            color:
                                                Color.fromARGB(255, 28, 61, 88),
                                            fontSize: 16.0,
                                          ),
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                            Positioned(
                              top: 50,
                              right: 8,
                              child: IconButton(
                                icon: Icon(Icons.delete, color: Colors.red),
                                onPressed: () {
                                  _showDeleteConfirmationDialog(
                                      context, key, data);
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    return DateFormat('EEEE, MMMM d').format(date);
  }

  String _formatDay(DateTime date) {
    return DateFormat('EEEE').format(date).toLowerCase();
  }

  void _fetchTimetableData(DateTime date) async {
    try {
      // Get the current user's ID
      String userId = FirebaseAuth.instance.currentUser!.uid;

      // Fetch user document
      DocumentSnapshot<Map<String, dynamic>> userDoc = await FirebaseFirestore
          .instance
          .collection('users')
          .doc(userId)
          .get();

      if (!userDoc.exists) {
        print("User document does not exist for ID: $userId");
        return;
      }

      // Get initials (e.g., "DRK")
      String initials = userDoc.get('initials');
      print("User initials: $initials");

      // Get the current day (e.g., "monday")
      String formattedDay = _formatDay(date);
      print("Fetching timetable for day: $formattedDay");

      // Fetch timetable document
      DocumentSnapshot<Map<String, dynamic>> timetableDoc =
          await FirebaseFirestore.instance
              .collection('users')
              .doc(userId)
              .collection(initials)
              .doc(formattedDay)
              .get();

      if (!timetableDoc.exists) {
        print("❌ Timetable for $formattedDay does not exist under $initials.");
        setState(() {
          _timetableData = {};
        });
        return;
      }

      // Successfully fetched timetable
      print("✅ Timetable found for $formattedDay!");
      final Map<String, dynamic> rawTimetableData = timetableDoc.data()!;

      // Filter substitution periods based on the selected date
      final Map<String, dynamic> filteredTimetableData = {};
      rawTimetableData.forEach((key, value) {
        if (value is List && value.length > 5) {
          bool isSubstitution = value[4] == 'yes';
          if (isSubstitution) {
            // Check if the substitution date matches the selected date
            DateTime substitutionDate = DateTime.parse(value[5]);
            if (isSameDay(substitutionDate, _selectedDate)) {
              print("Substitution Date $substitutionDate");
              print("Selected Date $_selectedDate");
              filteredTimetableData[key] = value; // Include substitution period
            }
          } else {
            filteredTimetableData[key] =
                value; // Include non-substitution periods
          }
        } else {
          filteredTimetableData[key] = value; // Include invalid/other entries
        }
      });

      // Build a sortable list of entries and sort by start time (data[1] like "09:00-09:45")
      List<MapEntry<String, List<dynamic>>> entries = filteredTimetableData
          .entries
          .where((e) =>
              e.value is List) // we expect each value to be a List<dynamic>
          .map((e) => MapEntry(e.key, List<dynamic>.from(e.value as List)))
          .toList();

      int toMinutes(String start) {
        final parts = start.split(':');
        final h = parts.isNotEmpty ? int.tryParse(parts[0]) ?? 0 : 0;
        final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
        return h * 60 + m;
      }

      entries.sort((a, b) {
        final timeA = (a.value.length > 1 && a.value[1] != null)
            ? a.value[1].toString()
            : '';
        final timeB = (b.value.length > 1 && b.value[1] != null)
            ? b.value[1].toString()
            : '';
        final startA =
            timeA.contains('-') ? timeA.split('-').first.trim() : timeA.trim();
        final startB =
            timeB.contains('-') ? timeB.split('-').first.trim() : timeB.trim();
        return toMinutes(startA).compareTo(toMinutes(startB));
      });

      setState(() {
        _timetableData =
            filteredTimetableData; // keep the raw map for deletes/other ops
        _sortedTimetable = entries; // use this for ordered display
      });
    } catch (e) {
      print("🔥 Error fetching timetable: $e");
    }
  }

  bool isSameDay(DateTime date1, DateTime date2) {
    return date1.year == date2.year &&
        date1.month == date2.month &&
        date1.day == date2.day;
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? pickedDate = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
    );

    if (pickedDate != null) {
      setState(() {
        _selectedDate = pickedDate;
      });

      _fetchTimetableData(pickedDate);
    }
  }

  void _logout(BuildContext context) async {
    await AuthService().signOut();
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (context) => LoginScreen()),
      (Route<dynamic> route) => false,
    );
  }

  void _loadUserNameInitials() async {
    try {
      String userId = FirebaseAuth.instance.currentUser!.uid;
      DocumentSnapshot<Map<String, dynamic>> userSnapshot =
          await FirebaseFirestore.instance
              .collection('users')
              .doc(userId)
              .get();

      if (userSnapshot.exists) {
        String fullName = userSnapshot.get('name');
        if (fullName.isNotEmpty) {
          List<String> nameParts = fullName.split(' ');
          String initials = nameParts.map((e) => e[0]).join('');
          setState(() {
            _userNameInitials = initials.toUpperCase();
          });
        }
      }
    } catch (error) {
      print('Error fetching user data: $error');
    }
  }

  void _openPopupMenu(BuildContext context) {
    final RenderBox appBarRenderBox = context.findRenderObject() as RenderBox;
    final Offset offset = appBarRenderBox.localToGlobal(
      Offset(appBarRenderBox.size.width - 40, kToolbarHeight),
      ancestor: context.findRenderObject(),
    );
    showMenu(
      context: context,
      position: RelativeRect.fromLTRB(offset.dx, offset.dy + 50, 20, 0),
      items: [
        PopupMenuItem<String>(
          value: 'Profile',
          height: 50,
          child: const Text('Profile'),
          onTap: () {
            Navigator.pushNamed(context, '/quotes1');
          },
        ),
        PopupMenuItem<String>(
          value: 'TimeTable',
          height: 50,
          child: Text('TimeTable'),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => TimetableDisplay()),
            );
          },
        ),
        PopupMenuItem<String>(
          value: 'Report',
          height: 50,
          child: Text('Report'),
          onTap: () {
            _openReport(context);
          },
        ),
        PopupMenuItem<String>(
          value: 'Add Classes',
          height: 50,
          child: const Text('Add Classes'),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => SettingsPage()),
            );
          },
        ),
        PopupMenuItem<String>(
          value: 'Previous',
          height: 50,
          child: Text('Edit Attendance'),
          onTap: () {
            _selectDate(context);
          },
        ),
        PopupMenuItem<String>(
          value: 'Logout',
          height: 50,
          child: Text('Logout'),
          onTap: () {
            _logout(context);
          },
        ),
      ],
    );
  }

  void _openReport(BuildContext context) async {
    try {
      String userId = FirebaseAuth.instance.currentUser!.uid;
      DocumentSnapshot<Map<String, dynamic>> userSnapshot =
          await FirebaseFirestore.instance
              .collection('users')
              .doc(userId)
              .get();

      if (userSnapshot.exists) {
        String role = userSnapshot.get('role');
        if (role == 'hod') {
          String facultyName = userSnapshot.get('name');

          // Fetch the list of subjects assigned to the HOD
          List<String> subjects = [];
          if (userSnapshot.data()!.containsKey('subjects')) {
            subjects = List<String>.from(userSnapshot.get('subjects'));
          }

          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) =>
                  HodReport(facultyName: facultyName, subjects: subjects),
            ),
          );
        } else if (role == 'faculty') {
          String facultyName = userSnapshot.get('name'); // Get faculty name
          Navigator.push(
            context,
            MaterialPageRoute(
                builder: (context) => FacultyReport(facultyName: facultyName)),
          );
        }
      }
    } catch (error) {
      print('Error fetching user role: $error');
    }
  }

  void _showDeleteConfirmationDialog(
      BuildContext context, String key, List<dynamic> data) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('Delete Period'),
          content: Text('Do you want to delete this period?'),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: Text('No'),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(context).pop();
                await _deletePeriod(key);
              },
              child: Text('Yes'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _deletePeriod(String key) async {
    try {
      String userId = FirebaseAuth.instance.currentUser!.uid;
      DocumentSnapshot<Map<String, dynamic>> userSnapshot =
          await FirebaseFirestore.instance
              .collection('users')
              .doc(userId)
              .get();

      if (userSnapshot.exists) {
        String initials = userSnapshot.get('initials');
        await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection(initials)
            .doc(_formatDay(_selectedDate))
            .update({
          key: FieldValue.delete(), // Remove the specific period
        });

        // 🔥 Refresh the timetable after deletion
        _fetchTimetableData(_selectedDate);
      }
    } catch (error) {
      print('Error deleting period: $error');
    }
  }
}
