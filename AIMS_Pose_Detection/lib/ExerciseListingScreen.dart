import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:pose_detection_realtime/Model/ExerciseDataModel.dart';
import 'package:pose_detection_realtime/DetectionScreen.dart'; // <-- import your screen

class Exerciselistingscreen extends StatefulWidget {
  const Exerciselistingscreen({super.key});

  @override
  State<Exerciselistingscreen> createState() => _ExerciselistingscreenState();
}

class _ExerciselistingscreenState extends State<Exerciselistingscreen> {
  final List<ExerciseDataModel> exerciseList = [];

  void loadData() {
    exerciseList.add(ExerciseDataModel("Push Ups", "pushup.gif", const Color(0xFF0B5F9C), 1));
    exerciseList.add(ExerciseDataModel("Squats", "squat.gif", const Color(0xFFDF5B09), 2));
    exerciseList.add(ExerciseDataModel("Plank to Downward Dog", "plank.gif", const Color(0xFFDB3636), 3));
    exerciseList.add(ExerciseDataModel("Jumping Jack", "jumping.gif", const Color(0xFF000000), 4));

    setState(() {}); // optional here since called from initState
  }

  @override
  void initState() {
    super.initState();
    loadData();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("AI Exercises")),
      backgroundColor: Colors.deepPurple.shade50, // page background
      body: ListView.builder(
        itemCount: exerciseList.length,
        itemBuilder: (context, index) {
          final item = exerciseList[index];

          return InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => DetectionScreen(exerciseDataModel: item),
                ),
              );
            }, // <-- semicolon removed (not needed) because this is a param
            child: Container(
              height: 150,
              margin: const EdgeInsets.all(10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: item.color, // use each item's color
                borderRadius: BorderRadius.circular(20),
                boxShadow: const [
                  BoxShadow(
                    blurRadius: 6,
                    offset: Offset(2, 4),
                    color: Colors.black26,
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias, // rounded corners clip children
              child: Stack(
                children: [
                  Align(
                    alignment: Alignment.bottomLeft,
                    child: Text(
                      item.title, // or item.name if your model uses that field
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox( // constrain the GIF
                        width: 130,
                        height: 110,
                        child: Image.asset(
                          'assets/${item.image}', // or item.asset
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}