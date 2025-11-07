// lib/main.dart - Complete Inventory Management App
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
// NOTE: Make sure to check your firebase_options file for the correct name
import 'firebase_options.dart';

// === 1. Main Initialization ===
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(InventoryApp());
}

// === 2. Item Data Model (Step 1) ===
class Item {
  final String? id; // optional for new items
  final String name;
  final int quantity;
  final double price;
  final String category;
  final DateTime createdAt;

  Item({
    this.id,
    required this.name,
    required this.quantity,
    required this.price,
    required this.category,
    required this.createdAt,
  });

  // Convert Item object to a Map for Firestore storage
  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'quantity': quantity,
      'price': price,
      'category': category,
      'createdAt': Timestamp.fromDate(createdAt), // Convert DateTime to Timestamp
    };
  }

  // Create Item object from a Firestore document snapshot (factory constructor)
  factory Item.fromMap(String id, Map<String, dynamic> map) {
    Timestamp timestamp = map['createdAt'] as Timestamp;

    return Item(
      id: id,
      name: map['name'] ?? 'N/A',
      quantity: (map['quantity'] as num?)?.toInt() ?? 0,
      price: (map['price'] as num?)?.toDouble() ?? 0.0,
      category: map['category'] ?? 'General',
      createdAt: timestamp.toDate(), // Convert Timestamp back to DateTime
    );
  }
}


// === 3. Firestore Service Layer (Step 2) ===
class FirestoreService {
  // Collection ID is 'items' as per the assignment
  final CollectionReference _itemsCollection =
  FirebaseFirestore.instance.collection('items');

  // Create a new item [cite: 153]
  Future<void> addItem(Item item) async {
    await _itemsCollection.add(item.toMap());
  }

  // Get a real-time stream of List<Item> [cite: 153]
  Stream<List<Item>> getItemsStream() {
    return _itemsCollection
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) {
      // Transform QuerySnapshot into List<Item>
      return snapshot.docs.map((doc) {
        return Item.fromMap(doc.id, doc.data() as Map<String, dynamic>);
      }).toList();
    });
  }

  // Update an existing item [cite: 153]
  Future<void> updateItem(Item item) async {
    if (item.id == null) {
      throw Exception("Cannot update item without an ID.");
    }
    await _itemsCollection.doc(item.id).update(item.toMap());
  }

  // Delete an item by ID [cite: 153]
  Future<void> deleteItem(String itemId) async {
    await _itemsCollection.doc(itemId).delete();
  }
}

// === 4. UI Structure (Step 3) ===
class InventoryApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Inventory Management App',
      theme: ThemeData(primarySwatch: Colors.blue),
      home: const InventoryHomePage(title: 'Inventory Home Page'),
    );
  }
}

class InventoryHomePage extends StatefulWidget {
  final String title;
  const InventoryHomePage({Key? key, required this.title}) : super(key: key);

  @override
  _InventoryHomePageState createState() => _InventoryHomePageState();
}

class _InventoryHomePageState extends State<InventoryHomePage> {
  final FirestoreService _firestoreService = FirestoreService();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: StreamBuilder<List<Item>>(
        stream: _firestoreService.getItemsStream(),
        builder: (context, snapshot) {

          // Handle loading state
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          // Handle error state
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          final items = snapshot.data;

          // Handle empty state
          if (items == null || items.isEmpty) {
            return const Center(child: Text('No inventory items found. Add some!'));
          }

          // Build ListView with item data
          return ListView.builder(
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              return ListTile(
                title: Text(item.name),
                subtitle: Text('Qty: ${item.quantity} | Price: \$${item.price.toStringAsFixed(2)} | Cat: ${item.category}'),
                trailing: const Icon(Icons.edit),
                // Edit Navigation [cite: 289-297]
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => AddEditItemScreen(item: item), // Pass item for editing
                    ),
                  );
                },
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          // Navigate to AddEditItemScreen for creating new item [cite: 282-288]
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const AddEditItemScreen()),
          );
        },
        tooltip: 'Add Item',
        child: const Icon(Icons.add),
      ),
    );
  }
}

// === 5. Add/Edit Form Screen ===
class AddEditItemScreen extends StatefulWidget {
  final Item? item; // Item is nullable for new items

  const AddEditItemScreen({Key? key, this.item}) : super(key: key);

  @override
  _AddEditItemScreenState createState() => _AddEditItemScreenState();
}

class _AddEditItemScreenState extends State<AddEditItemScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _nameController;
  late TextEditingController _quantityController;
  late TextEditingController _priceController;
  late TextEditingController _categoryController;

  bool get isEditing => widget.item != null; // Check if in edit mode

  @override
  void initState() {
    super.initState();
    // Initialize controllers with existing data if editing
    _nameController = TextEditingController(text: widget.item?.name);
    _quantityController = TextEditingController(text: widget.item?.quantity.toString());
    _priceController = TextEditingController(text: widget.item?.price.toString());
    _categoryController = TextEditingController(text: widget.item?.category);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _quantityController.dispose();
    _priceController.dispose();
    _categoryController.dispose();
    super.dispose();
  }

  // Handles both Create and Update logic
  void _saveItem() async {
    if (!_formKey.currentState!.validate()) return;

    // Create new Item object from form data
    final newItem = Item(
      id: widget.item?.id, // Keep ID if updating
      name: _nameController.text.trim(),
      quantity: int.tryParse(_quantityController.text) ?? 0,
      price: double.tryParse(_priceController.text) ?? 0.0,
      category: _categoryController.text.trim(),
      createdAt: widget.item?.createdAt ?? DateTime.now(), // Preserve original or set new time
    );

    try {
      if (isEditing) {
        await _firestoreService.updateItem(newItem);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Item updated successfully!')));
      } else {
        await _firestoreService.addItem(newItem);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Item added successfully!')));
      }
      Navigator.pop(context); // Go back to Home Screen
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error saving item: $e')));
    }
  }

  // Handles Delete logic
  void _deleteItem() async {
    if (!isEditing || widget.item?.id == null) return;

    await _firestoreService.deleteItem(widget.item!.id!);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Item deleted!')));
    Navigator.pop(context); // Go back to Home Screen
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Edit ${widget.item?.name}' : 'Add New Item'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Name'),
                validator: (value) => value!.isEmpty ? 'Name cannot be empty' : null,
              ),
              TextFormField(
                controller: _quantityController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Quantity'),
                validator: (value) => int.tryParse(value!) == null ? 'Enter a valid number' : null,
              ),
              TextFormField(
                controller: _priceController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Price'),
                validator: (value) => double.tryParse(value!) == null ? 'Enter a valid price' : null,
              ),
              TextFormField(
                controller: _categoryController,
                decoration: const InputDecoration(labelText: 'Category'),
                validator: (value) => value!.isEmpty ? 'Category cannot be empty' : null,
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _saveItem,
                child: Text(isEditing ? 'Update Item' : 'Add Item'),
              ),
              const SizedBox(height: 10),
              // Delete button only appears in edit mode [cite: 269]
              if (isEditing)
                ElevatedButton(
                  onPressed: _deleteItem,
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                  child: const Text('Delete Item'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}