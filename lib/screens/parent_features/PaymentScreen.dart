import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  late final String uid;

  @override
  void initState() {
    super.initState();
    uid = FirebaseAuth.instance.currentUser!.uid;
  }

  Stream<QuerySnapshot> getPaymentsStream() {
    return FirebaseFirestore.instance
        .collection('payments')
        .where('parentId', isEqualTo: uid)
        .orderBy('dueDate', descending: true)
        .snapshots();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Payments"), backgroundColor: Colors.teal),
      body: StreamBuilder<QuerySnapshot>(
        stream: getPaymentsStream(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(child: Text("No payments found."));
          }

          final payments = snapshot.data!.docs;
          return ListView.builder(
            itemCount: payments.length,
            itemBuilder: (context, index) {
              final payment = payments[index];
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                elevation: 3,
                child: ListTile(
                  title: Text(payment['title'] ?? 'Payment'),
                  subtitle: Text(
                    "Amount: ₦${payment['amount'] ?? '0'}\nDue: ${payment['dueDate'] != null ? (payment['dueDate'] as Timestamp).toDate().toLocal().toString().split(' ')[0] : 'N/A'}",
                  ),
                  trailing: Chip(
                    label: Text(
                      payment['status'] == 'paid' ? 'Paid' : 'Unpaid',
                      style: TextStyle(
                        color: payment['status'] == 'paid' ? Colors.green : Colors.red,
                      ),
                    ),
                    backgroundColor: Colors.grey[200],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
