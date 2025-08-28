import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class QuickMarkPage extends StatefulWidget {
  final String subject;
  final String section;
  final String time;
  final DateTime selectedDate;

  const QuickMarkPage({
    Key? key,
    required this.subject,
    required this.section,
    required this.time,
    required this.selectedDate,
  }) : super(key: key);

  @override
  _QuickMarkPageState createState() => _QuickMarkPageState();
}

class _QuickMarkPageState extends State<QuickMarkPage> {
  Map<String, bool> _attendanceData = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadStudentData();
  }

  Future<void> _loadStudentData() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('classes')
          .doc(widget.section)
          .get();

      if (snapshot.exists) {
        final data = snapshot.data();
        if (data != null) {
          Map<String, bool> loadedData = {};
          for (var key in data.keys) {
            if (data[key] is List<dynamic>) {
              List<dynamic> list = data[key];
              String roll = list[0];
              loadedData[roll] = false; // Default to absent
            }
          }
          setState(() {
            _attendanceData = loadedData;
            _loading = false;
          });
        }
      }
    } catch (error) {
      print('Error loading student data: $error');
    }
  }

  void _markAttendance(String roll, bool isPresent) {
    setState(() {
      _attendanceData[roll] = isPresent;
    });
  }

  void _saveAttendance() async {
    try {
      final formattedDate = '${widget.selectedDate.day}-${widget.selectedDate.month}-${widget.selectedDate.year}';
      final timeRange = widget.time.split('-');
      final startTime = timeRange[0];
      final endTime = timeRange[1];

      Map<String, String> attendanceToSave = {};
      _attendanceData.forEach((roll, isPresent) {
        attendanceToSave[roll] = isPresent ? 'p' : 'a';
      });

      await FirebaseFirestore.instance
          .collection('classes')
          .doc(widget.section)
          .collection(widget.subject)
          .doc('$formattedDate $startTime-$endTime')
          .set(attendanceToSave);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Attendance saved successfully!')),
      );

      Navigator.pop(context); // Go back to the previous screen
    } catch (error) {
      print('Error saving attendance: $error');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save attendance.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Quick Mark Attendance'),
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : GridView.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3, // Adjust this for the matrix structure
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              padding: const EdgeInsets.all(8.0),
              itemCount: _attendanceData.length,
              itemBuilder: (context, index) {
                final roll = _attendanceData.keys.elementAt(index);
                final isPresent = _attendanceData[roll] ?? false;

                return Card(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(roll),
                      Switch(
                        value: isPresent,
                        onChanged: (value) {
                          _markAttendance(roll, value);
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _saveAttendance,
        child: Icon(Icons.save),
      ),
    );
  }
}
