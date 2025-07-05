// lib/digital_id_screen.dart

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class DigitalIDScreen extends StatelessWidget {
  const DigitalIDScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        backgroundColor: Colors.blueAccent,
        elevation: 0,
        title: Text("Digital Student ID", style: GoogleFonts.poppins(fontSize: 18)),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.blueAccent, Colors.lightBlueAccent],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.blue.withOpacity(0.3),
                    blurRadius: 10,
                    offset: Offset(0, 6),
                  )
                ],
              ),
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 40,
                    backgroundImage: AssetImage('assets/profile.jpg'),
                  ),
                  const SizedBox(height: 10),
                  Text("Ahmad Shettima",
                      style: GoogleFonts.poppins(
                          fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                  Text("SS 3 Science",
                      style: GoogleFonts.poppins(fontSize: 14, color: Colors.white70)),
                  const Divider(color: Colors.white38, height: 30),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _infoColumn("ID", "STU-4021"),
                      _infoColumn("DOB", "12 Jan 2006"),
                      _infoColumn("Gender", "Male"),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Extra Feature: QR Code
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.grey.shade300,
                    blurRadius: 8,
                    offset: Offset(0, 4),
                  )
                ],
              ),
              child: Column(
                children: [
                  Text("Scan to verify ID",
                      style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 10),
                  Image.asset('assets/qr_code.png', height: 120), // Add this asset or use a QR generator
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoColumn(String label, String value) {
    return Column(
      children: [
        Text(label.toUpperCase(),
            style: GoogleFonts.poppins(fontSize: 12, color: Colors.white70)),
        const SizedBox(height: 4),
        Text(value,
            style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)),
      ],
    );
  }
}
