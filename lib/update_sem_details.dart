import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class UpdateSemDetailsPage extends StatefulWidget {
  const UpdateSemDetailsPage({Key? key}) : super(key: key);

  @override
  _UpdateSemDetailsPageState createState() => _UpdateSemDetailsPageState();
}

class _UpdateSemDetailsPageState extends State<UpdateSemDetailsPage> {
  final List<Map<String, dynamic>> _semDetails = [];
  List<String> _semRefs = [];

  @override
  void initState() {
    super.initState();
    _fetchSemRefs();
  }

  Future<void> _fetchSemRefs() async {
    final snapshot =
    await FirebaseFirestore.instance.collection('sem_ref').get();
    setState(() {
      _semDetails.clear();
      for (var doc in snapshot.docs) {
        _semDetails.add({
          'name': doc.id,
          'sem': doc.data()['Sem'].toString(), // Store sem as a string
          'isCustom': false
        });
      }
      _semRefs = snapshot.docs.map((doc) => doc.id).toList();
    });
  }

  void _addSemField() {
    setState(() {
      _semDetails.add({'name': '', 'sem': '1', 'isCustom': true}); // Default sem as string
    });
  }

  Future<void> _removeSemField(int index) async {
    String docName = _semDetails[index]['name'];
    if (!_semDetails[index]['isCustom']) {
      await FirebaseFirestore.instance
          .collection('sem_ref')
          .doc(docName)
          .delete();
    }
    setState(() {
      _semDetails.removeAt(index);
    });
  }

  Future<void> _saveSemDetails() async {
    for (var detail in _semDetails) {
      if (detail['name'].isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('sem_ref')
            .doc(detail['name'])
            .set({'Sem': detail['sem']}); // Save sem as a string
      }
    }
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Semester details updated successfully')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Update Sem Details',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      backgroundColor: const Color.fromARGB(255, 106, 141, 227),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                itemCount: _semDetails.length,
                itemBuilder: (context, index) {
                  return Row(
                    children: [
                      Expanded(
                        child: _semDetails[index]['isCustom']
                            ? TextField(
                          decoration: const InputDecoration(
                              labelText: 'Enter new name'),
                          onChanged: (value) {
                            _semDetails[index]['name'] = value;
                          },
                        )
                            : Text(_semDetails[index]['name'],
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(width: 10),
                      DropdownButton<String>(
                        value: _semDetails[index]['sem'],
                        items: List.generate(10, (i) => (i + 1).toString())
                            .map((sem) => DropdownMenuItem<String>(
                          value: sem,
                          child: Text(sem),
                        ))
                            .toList(),
                        onChanged: (value) {
                          setState(() {
                            _semDetails[index]['sem'] = value!;
                          });
                        },
                      ),
                      IconButton(
                        icon:
                        const Icon(Icons.remove_circle, color: Colors.red),
                        onPressed: () => _removeSemField(index),
                      ),
                    ],
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: _addSemField,
                  icon: const Icon(Icons.add),
                  label: const Text('Add'),
                ),
                const SizedBox(width: 20),
                ElevatedButton.icon(
                  onPressed: _saveSemDetails,
                  icon: const Icon(Icons.save),
                  label: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}