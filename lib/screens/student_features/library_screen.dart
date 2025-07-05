import 'package:flutter/material.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final List<_Book> books = [
    _Book("Flutter Development", "Jane Doe", true, "Programming", "assets/book.jpg"),
    _Book("Data Structures", "Prof. Isaac", false, "Computer Science", "assets/book.jpg"),
    _Book("African History", "Dr. M. Musa", true, "History", "assets/book.jpg"),
    _Book("Modern Physics", "Albert N.", false, "Science", "assets/book.jpg"),
    _Book("Intro to AI", "Eliza T.", true, "AI", "assets/book.jpg"),
    _Book("Cybersecurity", "A. Tech", true, "Security", "assets/book.jpg"),
    _Book("Mobile UX", "Lina Ray", false, "Design", "assets/book.jpg"),
    _Book("Linear Algebra", "Dr. Matrix", true, "Mathematics", "assets/book.jpg"),
    _Book("Quantum Tech", "E. Brain", true, "Science", "assets/book.jpg"),
    _Book("Neural Networks", "T. Brain", false, "AI", "assets/book.jpg"),
    _Book("Web Development", "Chris Dev", true, "Programming", "assets/book.jpg"),
    _Book("Digital Marketing", "Ada M.", true, "Business", "assets/book.jpg"),
    _Book("Game Design", "GameX", true, "Design", "assets/book.jpg"),
    _Book("Sociology 101", "Dr. Social", false, "Humanities", "assets/book.jpg"),
    _Book("Philosophy Basics", "Aristo T.", true, "Philosophy", "assets/book.jpg"),
    _Book("Project Management", "PM Pro", true, "Business", "assets/book.jpg"),
  ];


  final List<_Book> borrowedBooks = [];
  String query = "";

  @override
  Widget build(BuildContext context) {
    final filteredBooks = books
        .where((book) =>
    book.title.toLowerCase().contains(query.toLowerCase()) ||
        book.author.toLowerCase().contains(query.toLowerCase()) ||
        book.category.toLowerCase().contains(query.toLowerCase()))
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text("Library"),
        backgroundColor: Colors.deepOrange,
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            onPressed: () => _showBorrowedBooks(context),
          )
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: TextField(
              decoration: InputDecoration(
                hintText: "Search by title, author or category",
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onChanged: (value) {
                setState(() {
                  query = value;
                });
              },
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 0.6,
              ),
              itemCount: filteredBooks.length,
              itemBuilder: (context, index) {
                final book = filteredBooks[index];
                return GestureDetector(
                  onTap: () => _showBookDetails(context, book),
                  child: Card(
                    elevation: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
                            child: Image.asset(
                              book.imagePath,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(6.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(book.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.bold)),
                              Text(book.author, style: const TextStyle(fontSize: 12)),
                              Text(book.category,
                                  style: const TextStyle(fontSize: 11, color: Colors.grey)),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    book.available ? "Available" : "Out",
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: book.available ? Colors.green : Colors.red,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  if (book.available)
                                    IconButton(
                                      icon: const Icon(Icons.add_shopping_cart, size: 20),
                                      tooltip: "Borrow",
                                      onPressed: () => _borrowBook(book),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _borrowBook(_Book book) {
    setState(() {
      book.available = false;
      borrowedBooks.add(book);
    });
  }

  void _showBorrowedBooks(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Borrowed Books"),
        content: borrowedBooks.isEmpty
            ? const Text("No books borrowed yet.")
            : SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: borrowedBooks.length,
            itemBuilder: (context, index) {
              final book = borrowedBooks[index];
              return ListTile(
                leading: Image.asset(book.imagePath, width: 40, fit: BoxFit.cover),
                title: Text(book.title),
                subtitle: Text(book.author),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Close"),
          ),
        ],
      ),
    );
  }

  void _showBookDetails(BuildContext context, _Book book) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(book.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(book.imagePath, height: 120),
            ),
            const SizedBox(height: 10),
            Text("Author: ${book.author}"),
            Text("Category: ${book.category}"),
            const SizedBox(height: 12),
            Text(
              book.available
                  ? "This book is currently available for borrowing."
                  : "This book is currently borrowed.",
              style: TextStyle(color: book.available ? Colors.green : Colors.red),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Close"),
          ),
        ],
      ),
    );
  }
}

class _Book {
  final String title;
  final String author;
  bool available;
  final String category;
  final String imagePath;

  _Book(this.title, this.author, this.available, this.category, this.imagePath);
}
